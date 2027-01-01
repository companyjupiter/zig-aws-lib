//! Runs only against the loopback transport configured by loopback.py.
const std = @import("std");
const aws = @import("aws");
const sqs = aws.sqs;

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "EXAMPLE", .secret = "test-only" };
    const cost = try aws.costexplorer.getCostAndUsage(&client, a, .{
        .TimePeriod = .{ .Start = "2026-01-01", .End = "2026-01-02" },
        .Metrics = &.{"UnblendedCost"},
    });
    if (cost.ResultsByTime.len != 1) return error.BadPeriod;
    const metric = cost.ResultsByTime[0].Total.map.get("UnblendedCost") orelse return error.MissingMetric;
    if (!std.mem.eql(u8, metric.Amount, "0.01230") or !std.mem.eql(u8, metric.Unit, "USD")) return error.BadCost;
    const language_page = try aws.translate.listLanguages(&client, a, .{ .DisplayLanguageCode = "en", .MaxResults = 1 });
    if (language_page.Languages.len != 1 or !std.mem.eql(u8, language_page.Languages[0].LanguageCode, "ko") or !std.mem.eql(u8, language_page.Languages[0].LanguageName, "Korean") or !std.mem.eql(u8, language_page.NextToken orelse return error.MissingToken, "next")) return error.BadLanguage;
    const sso = aws.ssoadmin;
    const instance = "arn:aws:sso:::instance/ssoins-0123456789abcdef";
    const created = try sso.createPermissionSet(&client, a, .{ .InstanceArn = instance, .Name = "zig-demo" });
    const key = sso.Key{ .InstanceArn = instance, .PermissionSetArn = created.PermissionSetArn };
    const detail = try sso.describePermissionSet(&client, a, key);
    const listing = try sso.listPermissionSets(&client, a, .{ .InstanceArn = instance });
    if (!std.mem.eql(u8, detail.Name, "zig-demo") or listing.PermissionSets.len != 1 or !std.mem.eql(u8, listing.PermissionSets[0], created.PermissionSetArn)) return error.BadPermissionSet;
    try sso.deletePermissionSet(&client, a, key);
    const sf = aws.stepfunctions;
    const machine = try sf.createStateMachine(&client, a, "demo", "arn:aws:iam::123456789012:role/demo", "{}");
    const detail_sf = try sf.describeStateMachine(&client, a, machine.stateMachineArn);
    const started = try sf.startExecution(&client, a, detail_sf.stateMachineArn, "{}");
    const execution = try sf.describeExecution(&client, a, started.executionArn);
    if (!std.mem.eql(u8, execution.status, "RUNNING")) return error.BadExecution;
    try sf.deleteStateMachine(&client, a, machine.stateMachineArn);
    const first = try aws.kinesis.describeStream(&client, a, "stream-A");
    if (!first.HasMoreShards or first.Shards.len != 1) return error.BadFirstShard;
    const second = try aws.kinesis.describeStreamPage(&client, a, "stream-A", .{
        .ExclusiveStartShardId = first.Shards[0].ShardId,
        .Limit = 1,
    });
    if (second.HasMoreShards or second.Shards.len != 1 or !std.mem.eql(u8, second.Shards[0].ShardId, "shard-B")) return error.BadSecondShard;
    const url = try sqs.getQueueUrl(&client, a, "jobs");
    var pages = sqs.listQueuesPages(&client, init.gpa, .{ .QueueNamePrefix = "jobs", .MaxResults = 1 });
    defer pages.deinit();
    for ([_][]const u8{ url, try std.mem.concat(a, u8, &.{ url, "-dlq" }) }) |expected| {
        const page = try pages.next(a) orelse return error.MissingPage;
        if (page.QueueUrls.len != 1 or !std.mem.eql(u8, page.QueueUrls[0], expected)) return error.BadPage;
    }
    if (try pages.next(a) != null) return error.ExtraPage;
    const attrs = try sqs.getQueueAttributes(&client, a, url, &.{"VisibilityTimeout"});
    if (!std.mem.eql(u8, attrs.map.get("VisibilityTimeout") orelse return error.MissingAttribute, "30")) return error.BadAttribute;
    const sent = try sqs.sendMessage(&client, a, .{ .QueueUrl = url, .MessageBody = "demo" });
    const messages = try sqs.receiveMessage(&client, a, .{ .QueueUrl = url, .WaitTimeSeconds = 10 });
    if (messages.len != 1 or !std.mem.eql(u8, messages[0].MessageId, sent.MessageId)) return error.BadMessage;
    const handle = messages[0].ReceiptHandle;
    try sqs.changeMessageVisibility(&client, a, url, handle, 60);
    try sqs.deleteMessage(&client, a, url, handle);
    const lambda = aws.lambda;
    const echo = try lambda.invoke(&client, a, "arn:aws:lambda:us-east-1:123456789012:function:demo", "{ \"n\":1.0 }", .{ .Qualifier = "$LATEST" });
    if (echo.StatusCode != 200 or echo.FunctionError != null or echo.LogResult != null) return error.BadInvocation;
    try std.testing.expectEqualStrings("{ \"n\":1.0 }\n", echo.Payload);
    try std.testing.expectEqualStrings("$LATEST", echo.ExecutedVersion orelse return error.MissingVersion);
    client.timeout_policy = .{ .total_ms = 30_000 };
    const crash = try lambda.invoke(&client, a, "demo", "{}", .{ .LogType = .Tail });
    client.timeout_policy = .{};
    if (crash.StatusCode != 200 or crash.LogResult == null or crash.LogResult.?.len != 5464) return error.BadInvocation;
    try std.testing.expectEqualStrings("Unhandled", crash.FunctionError orelse return error.MissingFunctionError);
    try std.testing.expectEqualStrings("{\"errorMessage\":\"boom\"}", crash.Payload);
    const queued = try lambda.invoke(&client, a, "demo", "{}", .{ .InvocationType = .Event });
    if (queued.StatusCode != 202 or queued.Payload.len != 0) return error.BadInvocation;
    const dry = try lambda.invoke(&client, a, "demo", "", .{ .InvocationType = .DryRun });
    if (dry.StatusCode != 204 or dry.Payload.len != 0) return error.BadInvocation;
    try std.testing.expectError(error.Aws, lambda.invoke(&client, a, "demo", "{}", .{}));
    try std.testing.expectEqualStrings("ServiceException", client.last_aws_error.?.code);
    const cwd = std.Io.Dir.cwd();
    var env = std.process.Environ.Map.init(init.gpa);
    defer env.deinit();
    try env.put("AWS_ROLE_ARN", "arn:aws:iam::123456789012:role/Demo");
    try env.put("AWS_WEB_IDENTITY_TOKEN_FILE", "token");
    var role = aws.RoleProvider.init(&client, .{ .env = &env });
    defer role.deinit();
    const provider = role.provider();
    for ([_][]const u8{ "first+token", "rotated/token", "expired", "private" }, 0..) |value, i| {
        try cwd.writeFile(init.io, .{ .sub_path = "token", .data = value });
        const keys = provider.resolve(provider.context, init.io, 0);
        if (i < 2) {
            if (!std.mem.eql(u8, (try keys).access_key, if (i == 0) "KEY0" else "KEY1")) return error.BadRotation;
        } else if (i == 2) {
            if (keys) |_| return error.AcceptedExpired else |err| if (err != error.ExpiredCredentials) return err;
        } else {
            if (keys) |_| return error.ExpectedDenial else |err| if (err != error.Aws) return err;
            if (!std.mem.eql(u8, client.last_error, "AccessDenied")) return error.BadRoleError;
        }
    }
    try cwd.writeFile(init.io, .{ .sub_path = "roles", .data = "[profile top]\nrole_arn=arn:aws:iam::123456789012:role/Top\nsource_profile=middle\n[profile middle]\nrole_arn=arn:aws:iam::123456789012:role/Middle\nsource_profile=base\n" });
    try cwd.writeFile(init.io, .{ .sub_path = "base", .data = "[base]\naws_access_key_id=BASE\naws_secret_access_key=fixture\n" });
    role.options.name = "top";
    role.options.config_path = "roles";
    role.options.credentials_path = "base";
    const final = try provider.resolve(provider.context, init.io, 0);
    if (!std.mem.eql(u8, final.access_key, "KEY5") or !std.mem.eql(u8, client.credentials.?.access_key, "EXAMPLE")) return error.BadRoleChain;

    try env.put("AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE", "container-token");
    var container = aws.ContainerProvider.init(init.gpa, &env);
    defer container.deinit();
    const container_source = container.provider();
    for ([_][]const u8{ "first", "second", "broken", "large", "redirect" }, 0..) |name, i| {
        try std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = "container-token", .data = name });
        if (i == 0) {
            try env.put("AWS_CONTAINER_CREDENTIALS_RELATIVE_URI", "/first");
        } else {
            _ = env.swapRemove("AWS_CONTAINER_CREDENTIALS_RELATIVE_URI");
            try env.put("AWS_CONTAINER_CREDENTIALS_FULL_URI", try std.mem.concat(a, u8, &.{ "http://169.254.170.23/", name }));
        }
        const keys = container_source.resolve(container_source.context, init.io, 0) catch |err| {
            if ((i == 2 and err == error.UnexpectedEndOfInput) or (i == 3 and err == error.StreamTooLong) or (i == 4 and err == error.TooManyHttpRedirects)) continue;
            return err;
        };
        if (i >= 2 or !std.mem.eql(u8, keys.access_key, name)) return error.BadContainer;
    }

    var instance_profile = aws.ImdsProvider.init(init.gpa, &env);
    defer instance_profile.deinit();
    const imds = instance_profile.provider();
    try env.put("AWS_EC2_METADATA_DISABLED", "TRUE");
    try std.testing.expectError(error.MissingCredentials, imds.resolve(imds.context, init.io, 0));
    _ = env.swapRemove("AWS_EC2_METADATA_DISABLED");
    for ([_]i64{ 0, 100, 21600 }, [_][]const u8{ "K1N1", "K1N2", "K3N4" }) |now, want| {
        const result = try imds.resolve(imds.context, init.io, now);
        try std.testing.expectEqualStrings(want, result.access_key);
    }
    try std.testing.expectError(error.MetadataUnauthorized, imds.resolve(imds.context, init.io, 21601));
    try std.testing.expectError(error.MetadataUnavailable, imds.resolve(imds.context, init.io, 21602));

    try env.put("HOME", ".");
    var login = aws.SsoProvider.init(init.gpa, .{ .env = &env, .config_path = "missing" });
    defer login.deinit();
    const source_sso = login.provider();
    try std.testing.expectError(error.SsoLoginRequired, source_sso.resolve(source_sso.context, init.io, 1));
    login.options.config_path = "legacy";
    const legacy = try source_sso.resolve(source_sso.context, init.io, 1);
    try std.testing.expectEqual(@as(i64, 4000000000), legacy.expiration_unix);
    try std.testing.expectError(error.SsoLoginRequired, source_sso.resolve(source_sso.context, init.io, 60));
    login.options.config_path = "team";
    for ([_]i64{ 60, 61 }) |now| {
        const refreshed = try source_sso.resolve(source_sso.context, init.io, now);
        try std.testing.expectEqualStrings("SSO1", refreshed.access_key);
    }
    try std.testing.expectError(error.SsoRefreshFailed, source_sso.resolve(source_sso.context, init.io, 160));
    try std.testing.expectError(error.SsoLoginRequired, source_sso.resolve(source_sso.context, init.io, 161));
}
