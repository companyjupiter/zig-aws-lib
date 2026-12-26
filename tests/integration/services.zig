//! Run the public examples against isolated AWS Emulator fixtures.
const std = @import("std");
const aws = @import("aws");
const config = @import("transport");
const catalog = @import("catalog");
const S = []const u8;
const eq = std.mem.eql;

fn waitCloudMap(client: *aws.Client, a: std.mem.Allocator, id: S) !aws.cloudmap.Operation {
    for (0..30) |_| {
        const op = try aws.cloudmap.getOperation(client, a, id);
        if (eq(u8, op.Status, "SUCCESS")) return op;
        if (eq(u8, op.Status, "FAIL")) return error.CloudMapFailed;
        try client.http.io.sleep(.fromMilliseconds(250), .awake);
    }
    return error.CloudMapTimeout;
}

// Keep the signed host and query intact, connecting only to the container.
fn signedTransfer(client: *aws.Client, a: std.mem.Allocator, upload: bool) !void {
    const b = try aws.s3.Bucket.init(client, a, "examplebucket");
    const data = "Hello, Zig!";
    var hash: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(data, &hash, .{});
    const signed = if (upload) try b.presignUpload(a, "demo/presigned.txt", .{
        .expires_s = 60,
        .size = data.len,
        .content_type = "text/plain",
        .sha256 = hash,
    }) else null;
    const url = if (signed) |put| put.url else try b.presignDownload(a, "demo/hello.txt", .{ .expires_s = 60 });
    const local = try std.fmt.allocPrint(a, "https://localhost:{d}{s}", .{ config.port, url["https://".len + b.host.len ..] });
    var headers: std.ArrayList(std.http.Header) = .empty;
    if (signed) |put| {
        for (put.headers) |h| {
            if (eq(u8, h.name, "content-length") or eq(u8, h.name, "host") or eq(u8, h.name, "content-type")) continue;
            try headers.append(a, h);
        }
    }
    var output = std.Io.Writer.Allocating.init(a);
    const result = try client.http.fetch(.{
        .location = .{ .url = local },
        .method = if (upload) .PUT else .GET,
        .payload = if (upload) data else null,
        .headers = .{ .host = .{ .override = b.host }, .content_type = if (upload) .{ .override = "text/plain" } else .omit },
        .extra_headers = headers.items,
        .redirect_behavior = .not_allowed,
        .response_writer = &output.writer,
    });
    if (result.status != .ok) {
        std.debug.print("Presigned status {d}\n", .{@backingInt(result.status)});
        return error.PresignedRequestFailed;
    }
    const bytes = if (upload) try b.getObject(a, "demo/presigned.txt") else output.written();
    if (!eq(u8, bytes, data)) return error.BadObject;
}

fn run(comptime name: S, client: *aws.Client, init: std.process.Init) !void {
    const a = init.arena.allocator();
    if (comptime eq(u8, name, "s3-presign-download") or eq(u8, name, "s3-presign-upload")) {
        try signedTransfer(client, a, comptime eq(u8, name, "s3-presign-upload"));
    } else if (comptime eq(u8, name, "s3-get-object-to-writer")) {
        const bucket = try aws.s3.Bucket.init(client, a, "examplebucket");
        var bytes: [64]u8 = undefined;
        var writer: std.Io.Writer = .fixed(&bytes);
        try bucket.getObjectToWriter(a, "demo/hello.txt", &writer, bytes.len);
        if (!eq(u8, writer.buffered(), "Hello, Zig!")) return error.BadStreamedObject;
    } else if (comptime eq(u8, name, "s3-download-file")) {
        const bucket = try aws.s3.Bucket.init(client, a, "examplebucket");
        const dir = std.Io.Dir.cwd();
        defer dir.deleteFile(init.io, "verified-download") catch {};
        if (try bucket.downloadVerifiedFile(a, "demo/hello.txt", dir, "verified-download", .{}) != 11) return error.BadDownloadSize;
        const contents = try dir.readFileAlloc(init.io, "verified-download", a, .limited(64));
        if (!eq(u8, contents, "Hello, Zig!")) return error.BadDownload;
    } else if (comptime eq(u8, name, "dynamodb-map-struct")) {
        const Model = struct { pk: S, count: u32, payload: aws.dynamodb.mapper.Binary, note: ?S = null };
        const Key = struct { pk: S };
        const model: Model = .{ .pk = "mapper-demo", .count = 42, .payload = .{ .bytes = "\x00\xff" } };
        const item = try aws.dynamodb.mapper.marshal(a, model);
        const key = try aws.dynamodb.mapper.marshal(a, Key{ .pk = model.pk });
        _ = try aws.typed.call(client, a, .dynamo_put, .{ .TableName = "Example", .Item = item, .ConditionExpression = "attribute_not_exists(pk)" });
        errdefer {
            if (aws.typed.call(client, a, .dynamo_delete, .{ .TableName = "Example", .Key = key })) |_| {} else |_| {}
        }
        const response = try aws.typed.call(client, a, .dynamo_get, .{ .TableName = "Example", .Key = key, .ConsistentRead = true });
        const decoded = try aws.dynamodb.mapper.unmarshal(Model, a, response.Item orelse return error.MissingMappedItem, .{});
        if (decoded.count != 42 or !eq(u8, decoded.pk, model.pk) or !eq(u8, decoded.payload.bytes, model.payload.bytes) or decoded.note != null) return error.BadMappedItem;
        _ = try aws.typed.call(client, a, .dynamo_delete, .{ .TableName = "Example", .Key = key });
    } else if (comptime eq(u8, name, "kms-decrypt")) {
        const key_arn = init.environ_map.get("TEST_KEY") orelse return error.MissingKey;
        const info = try aws.kms.describeKey(client, a, "alias/zig-demo");
        if (!info.Enabled or !eq(u8, info.Arn, key_arn)) return error.WrongKeyMetadata;
        const aliases = try aws.kms.listAliases(client, a, info.KeyId, .{});
        if (aliases.Aliases.len != 1 or !eq(u8, aliases.Aliases[0].AliasName, "alias/zig-demo")) return error.WrongAlias;
        const rotation = try aws.kms.getKeyRotationStatus(client, a, info.KeyId);
        if (rotation.KeyRotationEnabled) return error.UnexpectedKeyRotation;
        try @field(catalog, "kms-tag-resource").run(client, a);
        const key_tags = try aws.kms.listResourceTags(client, a, info.KeyId, .{});
        if (key_tags.Tags.len != 1 or !eq(u8, key_tags.Tags[0].TagKey, "demo-owner") or !eq(u8, key_tags.Tags[0].TagValue, "platform")) return error.MissingKeyOwner;
        try @field(catalog, "kms-list-resource-tags").run(client, a);
        try @field(catalog, "kms-untag-resource").run(client, a);
        if ((try aws.kms.listResourceTags(client, a, info.KeyId, .{})).Tags.len != 0) return error.KeyOwnerRemains;
        try @field(catalog, "kms-get-key-rotation-status").run(client, a);
        std.debug.print("PASS KMS rotation status\n", .{});
        try @field(catalog, "kms-list-keys").run(client, a);
        std.debug.print("PASS KMS inventory and alias\n", .{});
        try @field(catalog, "kms-encrypt").roundTrip(client, a, key_arn);
        const encoded = init.environ_map.get("TEST_CIPHER") orelse return error.MissingCiphertext;
        const decoder = std.base64.standard.Decoder;
        const cipher = try a.alloc(u8, try decoder.calcSizeForSlice(encoded));
        try decoder.decode(cipher, encoded);
        const plain = try aws.kms.decrypt(client, a, init.environ_map.get("TEST_KEY").?, cipher, .{ .app = "demo" });
        defer std.crypto.secureZero(u8, plain);
        if (!eq(u8, plain, "fixture")) return error.BadPlaintext;
    } else if (comptime eq(u8, name, "sts-assume-role")) {
        const role = init.environ_map.get("TEST_ROLE") orelse return error.MissingRole;
        const credentials = try aws.sts.assumeRole(client, a, .{ .arn = role, .session_name = "example" });
        if (credentials.session_token.len == 0) return error.MissingToken;
        if (aws.sts.assumeRoleWithWebIdentity(client, a, .{ .arn = role, .session_name = "example" }, "fixture")) |_| return error.UnexpectedToken else |err| {
            if (err != error.Aws or !eq(u8, client.last_error, "InvalidIdentityToken")) return err;
        }
    } else {
        try @field(catalog, name).run(client, a);
    }
}

fn topics(client: *aws.Client, a: std.mem.Allocator) !void {
    const arn = try aws.sns.createTopic(client, a, "zig-demo");
    const page = try aws.sns.listTopics(client, a, null);
    if (page.arns.len != 1 or !eq(u8, page.arns[0], arn)) return error.MissingTopic;
    const sub = try @field(catalog, "sns-subscribe").connect(client, a, arn, "zig-subscriptions");
    const subscriptions = try aws.sns.listSubscriptionsByTopic(client, a, arn, null);
    if (subscriptions.items.len != 1 or !eq(u8, subscriptions.items[0].arn, sub) or !eq(u8, subscriptions.items[0].protocol, "sqs") or !eq(u8, subscriptions.items[0].topic_arn, arn)) return error.BadSubscription;
    try @field(catalog, "sns-list-subscriptions-by-topic").run(client, a);
    {
        const topic_attrs = try aws.sns.getTopicAttributes(client, a, arn);
        const sub_attrs = try aws.sns.getSubscriptionAttributes(client, a, sub);
        if (!eq(u8, topic_attrs.get("TopicArn") orelse "", arn) or !eq(u8, sub_attrs.get("TopicArn") orelse "", arn) or !eq(u8, sub_attrs.get("Protocol") orelse "", "sqs")) return error.WrongSnsAttributes;
        try @field(catalog, "sns-get-topic-attributes").run(client, a);
        std.debug.print("PASS SNS topic and subscription attributes\n", .{});
    }
    const id = try aws.sns.publish(client, a, arn, "안녕 + & Zig");
    if (id.len == 0) return error.MissingMessageId;
    {
        const dlq = try aws.sqs.getQueueUrl(client, a, "zig-dlq");
        const sources = try aws.sqs.listDeadLetterSourceQueues(client, a, .{ .QueueUrl = dlq });
        if (sources.QueueUrls.len != 1 or !std.mem.endsWith(u8, sources.QueueUrls[0], "/zig-source")) return error.BadQueueSources;
        try @field(catalog, "sqs-list-dead-letter-source-queues").run(client, a);
        std.debug.print("PASS SQS dead-letter sources\n", .{});
    }
    const queue_url = try aws.sqs.getQueueUrl(client, a, "zig-subscriptions");
    {
        try aws.sqs.tagQueue(client, a, queue_url, &.{.{ .key = "team", .value = "demo" }});
        const tags = try aws.sqs.listQueueTags(client, a, queue_url);
        if (!eq(u8, tags.map.get("team") orelse "", "demo")) return error.MissingQueueTag;
        try @field(catalog, "sqs-list-queue-tags").run(client, a);
        try aws.sqs.untagQueue(client, a, queue_url, &.{"team"});
        const remaining = try aws.sqs.listQueueTags(client, a, queue_url);
        if (remaining.map.contains("team")) return error.UnexpectedQueueTag;
        std.debug.print("PASS SQS queue tag lifecycle\n", .{});
    }
    const deliveries = try aws.sqs.receiveMessage(client, a, .{ .QueueUrl = queue_url, .WaitTimeSeconds = 5 });
    if (deliveries.len != 1) return error.MissingSnsDelivery;
    const envelope = try std.json.parseFromSliceLeaky(struct { MessageId: S, Message: S, TopicArn: S }, a, deliveries[0].Body, .{ .ignore_unknown_fields = true });
    if (!eq(u8, envelope.MessageId, id) or !eq(u8, envelope.Message, "안녕 + & Zig") or !eq(u8, envelope.TopicArn, arn)) return error.WrongNotification;
    try aws.sqs.deleteMessage(client, a, queue_url, deliveries[0].ReceiptHandle);
    const typed_sent = try aws.typed.call(client, a, .sqs_send, .{ .QueueUrl = queue_url, .MessageBody = "typed" });
    const typed_messages = try aws.typed.call(client, a, .sqs_receive, .{ .QueueUrl = queue_url, .MaxNumberOfMessages = 1, .WaitTimeSeconds = 5 });
    if (typed_messages.len != 1 or !eq(u8, typed_messages[0].MessageId, typed_sent.MessageId)) return error.BadTypedMessage;
    try aws.typed.call(client, a, .sqs_delete, .{ .QueueUrl = queue_url, .ReceiptHandle = typed_messages[0].ReceiptHandle });
    std.debug.print("PASS typed SQS send, receive and delete\n", .{});
    {
        const url = try aws.sqs.createQueue(client, a, "zig-batch");
        try @field(catalog, "sqs-send-message-batch").run(client, a);
        var seen = [_]bool{ false, false };
        for (0..2) |_| {
            const messages = try aws.sqs.receiveMessage(client, a, .{ .QueueUrl = url, .WaitTimeSeconds = 5 });
            if (messages.len != 1) return error.MissingBatchJob;
            const job = try std.json.parseFromSliceLeaky(struct { invoice: u8 }, a, messages[0].Body, .{});
            if (job.invoice < 1 or job.invoice > 2 or seen[job.invoice - 1]) return error.BadBatchJob;
            seen[job.invoice - 1] = true;
            try aws.sqs.deleteMessage(client, a, url, messages[0].ReceiptHandle);
        }
        try @field(catalog, "sqs-delete-message-batch").run(client, a);
        std.debug.print("PASS SQS batch deletion\n", .{});
        try aws.sqs.deleteQueue(client, a, url);
        std.debug.print("PASS SQS batch delivery\n", .{});
    }
    {
        const orders = try aws.sqs.createQueue(client, a, "orders");
        const emails = try aws.sqs.createQueue(client, a, "emails");
        try @field(catalog, "client-parallel").run(client, a);
        try aws.sqs.deleteQueue(client, a, orders);
        try aws.sqs.deleteQueue(client, a, emails);
        std.debug.print("PASS parallel requests over TLS\n", .{});
    }
    try aws.sns.unsubscribe(client, a, sub);
    if ((try aws.sns.listSubscriptionsByTopic(client, a, arn, null)).items.len != 0) return error.UnsubscribeFailed;
    std.debug.print("PASS SNS subscription, SQS delivery and unsubscribe\n", .{});
    try aws.sns.deleteTopic(client, a, arn);
    if ((try aws.sns.listTopics(client, a, null)).arns.len != 0) return error.DeleteFailed;
    std.debug.print("PASS SNS create, list, publish, delete\n", .{});
}

fn pagination(client: *aws.Client, gpa: std.mem.Allocator) !void {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const table = "zig-pages";
    _ = try aws.dynamodb.createTable(client, a, .{ .name = table, .partition_key = .{ .name = "pk" }, .sort_key = .{ .name = "sk", .kind = .N } });
    const wait: aws.wait.Options = .{ .min_delay_ms = 100, .max_wait_ms = 15_000 };
    try aws.dynamodb.waitForTable(client, table, .active, wait);
    const numbers = [_]S{ "1", "2", "3", "4", "5" };
    for (numbers, 0..) |n, i| {
        // The filter below leaves the second page, items 3 and 4, empty.
        _ = try aws.dynamodb.putItem(client, a, .{ .TableName = table, .Item = .{ .pk = .{ .S = "a" }, .sk = .{ .N = n }, .keep = .{ .BOOL = i < 2 or i > 3 } } });
    }
    {
        const request = .{
            .TableName = table,
            .KeyConditionExpression = "pk = :pk",
            .FilterExpression = "keep = :keep",
            .ExpressionAttributeValues = .{ .@":pk" = .{ .S = "a" }, .@":keep" = .{ .BOOL = true } },
            .Limit = 2,
        };
        var pages = aws.dynamodb.queryPages(client, gpa, request);
        defer pages.deinit();
        for ([_]usize{ 2, 0, 1 }) |expected| {
            _ = arena.reset(.free_all);
            const page = try pages.next(a) orelse return error.MissingQueryPage;
            if (page.Items.len != expected) return error.BadQueryPage;
        }
        if (try pages.next(a) != null) return error.ExtraQueryPage;
    }
    {
        var pages = aws.dynamodb.scanPages(client, gpa, .{ .TableName = table, .Limit = 1 });
        defer pages.deinit();
        var count: usize = 0;
        while (try pages.next(a)) |page| {
            for (page.Items) |item| {
                if (!eq(u8, item.object.get("sk").?.object.get("N").?.string, numbers[count])) return error.BadScanOrder;
                count += 1;
            }
            _ = arena.reset(.free_all);
        }
        if (count != numbers.len) return error.MissingScanItems;
    }
    std.debug.print("PASS DynamoDB query and scan page iteration\n", .{});
    _ = try aws.dynamodb.deleteTable(client, a, table);
    try aws.dynamodb.waitForTable(client, table, .deleted, wait);
    {
        const names = [_]S{ "/zig-pages/a", "/zig-pages/b", "/zig-pages/c" };
        for (names) |name| _ = try aws.ssm.putParameter(client, a, .{ .Name = name, .Value = "x", .Type = .String });
        var pages = aws.ssm.describeParametersPages(client, gpa, .{ .MaxResults = 1 });
        defer pages.deinit();
        var count: usize = 0;
        while (try pages.next(a)) |page| {
            if (page.Parameters.len > 1) return error.BadParameterPage;
            for (page.Parameters) |parameter| count += @intFromBool(std.mem.startsWith(u8, parameter.Name, "/zig-pages/"));
            _ = arena.reset(.free_all);
        }
        if (count != names.len) return error.MissingPagedParameters;
        for (names) |name| try aws.ssm.deleteParameter(client, a, name);
        std.debug.print("PASS SSM page iteration\n", .{});
    }
    {
        var pages = aws.kms.listKeysPages(client, gpa, .{ .Limit = 1 });
        defer pages.deinit();
        var count: usize = 0;
        while (try pages.next(a)) |page| {
            if (page.Keys.len != 1) return error.BadKeyPage;
            count += 1;
            _ = arena.reset(.free_all);
        }
        if (count != (try aws.kms.listKeys(client, a, .{})).Keys.len or count < 2) return error.MissingPagedKeys;
        std.debug.print("PASS KMS page iteration\n", .{});
    }
    {
        // ListTopics returns 100 topics per page and has no size option.
        var arns: [101]S = undefined;
        for (&arns, 0..) |*arn, i| arn.* = try aws.sns.createTopic(client, a, try std.fmt.allocPrint(a, "zig-page-{d}", .{i}));
        var pages = aws.sns.listTopicsPages(client, gpa);
        defer pages.deinit();
        var count: usize = 0;
        var requests: usize = 0;
        while (try pages.next(a)) |page| {
            requests += 1;
            for (page.arns) |arn| count += @intFromBool(std.mem.find(u8, arn, ":zig-page-") != null);
        }
        if (count != 101 or requests < 2) return error.MissingPagedTopics;
        for (arns) |arn| try aws.sns.deleteTopic(client, a, arn);
        std.debug.print("PASS SNS page iteration\n", .{});
    }
}

pub fn main(init: std.process.Init) !void {
    if (!config.loopback or !config.tls) @compileError("requires AWS Emulator over local TLS");
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    errdefer if (client.last_aws_error) |e| std.debug.print("Last AWS error: {d} {s}\n", .{ e.status, e.code });
    client.test_port = config.port;
    const now = std.Io.Clock.real.now(init.io);
    try client.http.ca_bundle.addCertsFromFilePath(init.gpa, init.io, now, .cwd(), "ca.pem");
    client.http.now = now;
    client.credentials = .{
        .access_key = init.environ_map.get("AWS_ACCESS_KEY_ID") orelse return error.MissingTestKey,
        .secret = init.environ_map.get("AWS_SECRET_ACCESS_KEY") orelse return error.MissingTestSecret,
    };
    const cases = .{
        "sts-get-caller-identity",                   "typed-sts",                       "sts-assume-role",    "ec2-describe-instances",
        "s3-put-bytes",                              "s3-put-object",                   "s3-head-object",     "s3-get-object",
        "s3-get-object-to-writer",                   "s3-download-file",                "s3-list-objects-v2", "s3-presign-download",
        "s3-presign-upload",                         "client-request",                  "typed-s3",           "s3-delete-object",
        "dynamodb-list-tables",                      "dynamodb-put-item",               "typed-dynamodb",     "dynamodb-map-struct",
        "dynamodb-get-item",                         "dynamodb-update-item",            "dynamodb-query",     "dynamodb-scan",
        "dynamodb-delete-item",                      "client-json",                     "client-json-at",     "ssm-get-parameter",
        "ssm-get-parameters-by-path",                "secretsmanager-get-secret-value", "kms-decrypt",        "bedrock-converse",
        "bedrock-invoke-model",                      "costexplorer-get-cost-and-usage", "iam-rds",            "iam-elasti-cache",
        "iam-elasti-cache-serverless",               "credentials-provider",            "sigv4-sign",         "bedrock-converse-stream",
        "bedrock-invoke-model-with-response-stream",
    };
    if (init.environ_map.get("TEST_MUTANT") == null) {
        const a = init.arena.allocator();
        const page = try aws.bcmdataexports.listTables(&client, a, .{ .MaxResults = 1 });
        if ((page.Tables orelse return error.MissingTables).len != 1) return error.BadTablePage;
        const next = page.NextToken orelse return error.MissingTableToken;
        const second = try aws.bcmdataexports.listTables(&client, a, .{ .MaxResults = 1, .NextToken = next });
        if ((second.Tables orelse return error.MissingTables).len != 1) return error.BadTablePage;
        const table = try aws.bcmdataexports.getTable(&client, a, .{ .TableName = "COST_AND_USAGE_REPORT" });
        if (!eq(u8, table.TableName orelse "", "COST_AND_USAGE_REPORT")) return error.WrongTable;
        if ((table.Schema orelse return error.MissingSchema).len == 0) return error.MissingColumns;
        if (table.TableProperties == null) return error.MissingTableProperties;
        std.debug.print("PASS BCM Data Exports table pages and schema\n", .{});
        try topics(&client, a);
        try pagination(&client, init.gpa);
    }
    if (init.environ_map.get("TEST_MUTANT") == null) {
        const a = init.arena.allocator();
        try aws.cloudwatch.putMetricData(&client, a, "Demo", &.{.{ .MetricName = "Jobs", .Value = 42, .Unit = "Count" }});
        const metrics = try aws.cloudwatch.listMetrics(&client, a, .{ .Namespace = "Demo", .MetricName = "Jobs" });
        if (metrics.Metrics.len != 1 or !eq(u8, metrics.Metrics[0].MetricName, "Jobs")) return error.MissingMetric;
        {
            try @field(catalog, "cloudwatch-put-metric-alarm").run(&client, a);
            const query = aws.cloudwatch.AlarmQuery{ .AlarmNamePrefix = "zig-demo-", .MaxRecords = 20 };
            const alarms = try aws.cloudwatch.describeAlarms(&client, a, query);
            if (alarms.MetricAlarms.len != 1) return error.MissingAlarm;
            const alarm = alarms.MetricAlarms[0];
            if (!eq(u8, alarm.MetricName orelse "", "Jobs") or alarm.Threshold != 40 or alarm.ActionsEnabled != false or alarm.StateValue.len == 0) return error.WrongAlarm;
            try @field(catalog, "cloudwatch-enable-alarm-actions").run(&client, a);
            if ((try aws.cloudwatch.describeAlarms(&client, a, query)).MetricAlarms[0].ActionsEnabled != true) return error.ExpectedEnabledActions;
            try @field(catalog, "cloudwatch-disable-alarm-actions").run(&client, a);
            if ((try aws.cloudwatch.describeAlarms(&client, a, query)).MetricAlarms[0].ActionsEnabled != false) return error.ExpectedDisabledActions;
            std.debug.print("PASS CloudWatch alarm actions\n", .{});
            try @field(catalog, "cloudwatch-delete-alarms").run(&client, a);
            if ((try aws.cloudwatch.describeAlarms(&client, a, query)).MetricAlarms.len != 0) return error.AlarmStillExists;
            std.debug.print("PASS CloudWatch metric alarm lifecycle\n", .{});
        }
        std.debug.print("PASS CloudWatch publish and list\n", .{});
        {
            const ecs = aws.ecs;
            const cluster = try ecs.createCluster(&client, a, "zig-demo");
            const listing = try ecs.listClusters(&client, a, .{});
            var found = false;
            for (listing.clusterArns) |arn| {
                if (eq(u8, arn, cluster.clusterArn)) found = true;
            }
            if (!found) return error.MissingCluster;
            const batch = try ecs.describeClusters(&client, a, &.{cluster.clusterArn});
            if (batch.failures.len != 0 or batch.clusters.len != 1 or !eq(u8, batch.clusters[0].clusterName, "zig-demo")) return error.WrongCluster;
            {
                const services = try ecs.listServices(&client, a, "zig-app", .{});
                if (services.serviceArns.len != 1) return error.MissingEcsService;
                const info = try ecs.describeServices(&client, a, "zig-app", services.serviceArns);
                if (info.services.len != 1 or !eq(u8, info.services[0].serviceName, "api") or info.services[0].desiredCount != 0) return error.WrongService;
                if ((try ecs.listTasks(&client, a, "zig-app", .{})).taskArns.len != 0) return error.UnexpectedTask;
                try @field(catalog, "ecs-list-services").run(&client, a);
                std.debug.print("PASS ECS service and task inventory\n", .{});
            }
            {
                try @field(catalog, "ecs-tag-resource").run(&client, a);
                const tagged = try ecs.listTagsForResource(&client, a, cluster.clusterArn);
                if (tagged.len != 1 or !eq(u8, tagged[0].key, "owner") or !eq(u8, tagged[0].value, "analytics")) return error.WrongOwner;
                try @field(catalog, "ecs-list-tags-for-resource").run(&client, a);
                try @field(catalog, "ecs-untag-resource").run(&client, a);
                if ((try ecs.listTagsForResource(&client, a, cluster.clusterArn)).len != 0) return error.OwnerRemains;
                std.debug.print("PASS ECS tags\n", .{});
            }
            const removed = try ecs.deleteCluster(&client, a, cluster.clusterArn);
            if (!eq(u8, removed.clusterArn, cluster.clusterArn)) return error.WrongCluster;
            std.debug.print("PASS ECS cluster lifecycle\n", .{});
        }
        {
            const glue = aws.glue;
            try glue.createDatabase(&client, a, .{ .Name = "zig_demo", .Description = "Demo" });
            const db = try glue.getDatabase(&client, a, "zig_demo");
            if (!eq(u8, db.Description orelse return error.MissingDescription, "Demo")) return error.WrongDatabase;
            const listing = try glue.getDatabases(&client, a, .{});
            var found = false;
            for (listing.DatabaseList) |item| {
                if (eq(u8, item.Name, "zig_demo")) found = true;
            }
            if (!found) return error.MissingDatabase;
            {
                const tables = try glue.getTables(&client, a, "zig_catalog", .{});
                if (tables.TableList.len != 1) return error.ExpectedGlueTable;
                const catalog_table = try glue.getTable(&client, a, "zig_catalog", tables.TableList[0].Name);
                const partitions = try glue.getPartitions(&client, a, "zig_catalog", catalog_table.Name, .{});
                if (catalog_table.PartitionKeys.len != 1 or partitions.Partitions.len != 1 or partitions.Partitions[0].Values.len != 1 or !eq(u8, partitions.Partitions[0].Values[0], "2026-01-01")) return error.WrongGluePartition;
                const history = try glue.getTableVersions(&client, a, "zig_catalog", catalog_table.Name, .{});
                if (history.TableVersions.len == 0) return error.MissingTableHistory;
                const revision = try glue.getTableVersion(&client, a, "zig_catalog", catalog_table.Name, history.TableVersions[0].VersionId);
                if (!eq(u8, revision.VersionId, history.TableVersions[0].VersionId) or !eq(u8, revision.Table.Name, catalog_table.Name) or revision.Table.PartitionKeys.len != 1) return error.WrongTableRevision;
                try @field(catalog, "glue-get-table-versions").run(&client, a);
                try @field(catalog, "glue-get-table-version").run(&client, a);
                std.debug.print("PASS Glue table revisions\n", .{});
                try @field(catalog, "glue-get-tables").run(&client, a);
                std.debug.print("PASS Glue table and partition report\n", .{});
            }
            try glue.deleteDatabase(&client, a, "zig_demo");
            std.debug.print("PASS Glue database lifecycle\n", .{});
        }
        {
            const athena = aws.athena;
            try athena.createWorkGroup(&client, a, .{ .Name = "zig_demo", .Description = "Demo" });
            const group = try athena.getWorkGroup(&client, a, "zig_demo");
            if (!eq(u8, group.Name, "zig_demo") or !eq(u8, group.Description orelse return error.MissingDescription, "Demo")) return error.WrongWorkGroup;
            const listing = try athena.listWorkGroups(&client, a, .{});
            var found = false;
            for (listing.WorkGroups) |item| {
                if (eq(u8, item.Name, "zig_demo")) found = true;
            }
            if (!found) return error.MissingWorkGroup;
            {
                const ids = try athena.listNamedQueries(&client, a, "primary", null);
                if (ids.NamedQueryIds.len != 1) return error.ExpectedNamedQuery;
                const saved = try athena.getNamedQuery(&client, a, ids.NamedQueryIds[0]);
                const results = try athena.batchGetNamedQuery(&client, a, ids.NamedQueryIds);
                if (!eq(u8, saved.Name, "zig-demo") or results.NamedQueries.len != 1 or results.UnprocessedNamedQueryIds.len != 0 or !eq(u8, results.NamedQueries[0].NamedQueryId, saved.NamedQueryId)) return error.WrongNamedQuery;
                try @field(catalog, "athena-list-named-queries").run(&client, a);
                std.debug.print("PASS Athena saved query inventory\n", .{});
            }
            try @field(catalog, "athena-update-named-query").run(&client, a);
            if ((try athena.listNamedQueries(&client, a, "primary", null)).NamedQueryIds.len != 1) return error.QueryCleanupFailed;
            std.debug.print("PASS Athena saved query edits\n", .{});
            try athena.deleteWorkGroup(&client, a, "zig_demo");
            std.debug.print("PASS Athena workgroup lifecycle\n", .{});
        }
        {
            const acm = aws.acm;
            const arn = try acm.requestCertificate(&client, a, .{ .DomainName = "zig.example.com" });
            const cert = try acm.describeCertificate(&client, a, arn);
            if (!eq(u8, cert.CertificateArn, arn) or !eq(u8, cert.DomainName, "zig.example.com")) return error.WrongCertificate;
            const listing = try acm.listCertificates(&client, a, .{});
            var found = false;
            for (listing.CertificateSummaryList) |item| {
                if (eq(u8, item.CertificateArn, arn)) found = true;
            }
            if (!found) return error.MissingCertificate;
            {
                const team_tag = acm.Tag{ .Key = "team", .Value = "demo" };
                try acm.addTagsToCertificate(&client, a, arn, &.{team_tag});
                const tags = try acm.listTagsForCertificate(&client, a, arn);
                if (tags.len != 1 or !eq(u8, tags[0].Key, "team") or !eq(u8, tags[0].Value orelse "", "demo")) return error.MissingCertificateTag;
                try @field(catalog, "acm-list-tags-for-certificate").run(&client, a);
                try acm.removeTagsFromCertificate(&client, a, arn, &.{team_tag});
                if ((try acm.listTagsForCertificate(&client, a, arn)).len != 0) return error.UnexpectedCertificateTag;
                std.debug.print("PASS ACM certificate tag lifecycle\n", .{});
            }
            try acm.deleteCertificate(&client, a, arn);
            std.debug.print("PASS ACM certificate lifecycle\n", .{});
        }
        {
            const rek = aws.rekognition;
            const created = try rek.createCollection(&client, a, "zig-demo");
            const info = try rek.describeCollection(&client, a, "zig-demo");
            // The emulator omits "arn:" only in CreateCollection.
            const created_id = if (std.mem.startsWith(u8, created.CollectionArn, "arn:")) created.CollectionArn[4..] else created.CollectionArn;
            if (!std.mem.startsWith(u8, info.CollectionARN, "arn:") or !eq(u8, info.CollectionARN[4..], created_id) or info.FaceCount != 0) return error.WrongCollection;
            const listing = try rek.listCollections(&client, a, .{});
            var found = false;
            for (listing.CollectionIds) |id| {
                if (eq(u8, id, "zig-demo")) found = true;
            }
            if (!found) return error.MissingCollection;
            if (try rek.deleteCollection(&client, a, "zig-demo") != 200) return error.DeleteCollectionFailed;
            std.debug.print("PASS Rekognition collection lifecycle\n", .{});
        }
        {
            const tr = aws.transcribe;
            const created = try tr.createVocabulary(&client, a, .{ .VocabularyName = "zig-demo", .LanguageCode = "en-US", .Phrases = &.{"Zig"} });
            var info = try tr.getVocabulary(&client, a, created.VocabularyName);
            for (0..20) |_| {
                if (!eq(u8, info.VocabularyState, "PENDING")) break;
                try init.io.sleep(.fromMilliseconds(250), .awake);
                info = try tr.getVocabulary(&client, a, created.VocabularyName);
            }
            if (!eq(u8, info.VocabularyState, "READY")) return error.VocabularyNotReady;
            if (!eq(u8, info.VocabularyName, "zig-demo") or !eq(u8, info.LanguageCode, "en-US")) return error.WrongVocabulary;
            const listing = try tr.listVocabularies(&client, a, .{});
            var found = false;
            for (listing.Vocabularies) |item| {
                if (eq(u8, item.VocabularyName, "zig-demo")) found = true;
            }
            if (!found) return error.MissingVocabulary;
            try tr.deleteVocabulary(&client, a, "zig-demo");
            std.debug.print("PASS Transcribe vocabulary lifecycle\n", .{});
        }
        {
            const translate = aws.translate;
            const result = try translate.translateText(&client, a, .{ .Text = "Hello", .SourceLanguageCode = "en", .TargetLanguageCode = "ko" });
            if (result.TranslatedText.len == 0 or !eq(u8, result.SourceLanguageCode, "en") or !eq(u8, result.TargetLanguageCode, "ko")) return error.BadTranslation;
            if (translate.listLanguages(&client, a, .{})) |languages| {
                if (languages.Languages.len == 0) return error.NoLanguages;
                std.debug.print("PASS Translate ListLanguages\n", .{});
            } else |err| {
                if (err != error.Aws or !eq(u8, client.last_error, "NotImplemented")) return err;
                std.debug.print("SKIP Translate ListLanguages NotImplemented by emulator\n", .{});
            }
            _ = try translate.listTerminologies(&client, a, .{});
            std.debug.print("PASS Translate text and terminologies\n", .{});
        }
        {
            const comp = aws.comprehend;
            const input = comp.Input{ .Text = "I love visiting Seattle in the summer.", .LanguageCode = "en" };
            const languages = try comp.detectDominantLanguage(&client, a, input.Text);
            if (languages.Languages.len == 0 or languages.Languages[0].LanguageCode.len == 0) return error.MissingLanguage;
            const sentiment = try comp.detectSentiment(&client, a, input);
            if (sentiment.Sentiment.len == 0) return error.MissingSentiment;
            const phrases = try comp.detectKeyPhrases(&client, a, input);
            const entities = try comp.detectEntities(&client, a, input);
            for ([_][]const comp.Span{ phrases.KeyPhrases, entities.Entities }) |spans| {
                for (spans) |span| if (span.BeginOffset > span.EndOffset or span.EndOffset > input.Text.len) return error.InvalidSpan;
            }
            std.debug.print("PASS Comprehend language, sentiment, key phrases and entities\n", .{});
        }
        {
            const ct = aws.cloudtrail;
            const trails = try ct.listTrails(&client, a, null);
            const described_trails = try ct.describeTrails(&client, a, .{});
            if (trails.Trails.len != 1 or described_trails.trailList.len != 1) return error.UnexpectedTrail;
            const trail_id = trails.Trails[0].TrailARN;
            const trail_status = try ct.getTrailStatus(&client, a, trail_id);
            const selectors = try ct.getEventSelectors(&client, a, trail_id);
            if (trail_status.IsLogging or selectors.EventSelectors.len != 1 or selectors.EventSelectors[0].IncludeManagementEvents != true) return error.WrongTrailSettings;
            try @field(catalog, "cloudtrail-get-trail-status").run(&client, a);
            std.debug.print("PASS CloudTrail logging and event selectors\n", .{});
            const events_page = try ct.lookupEvents(&client, a, .{ .MaxResults = 1, .LookupAttributes = &.{.{ .AttributeKey = "EventName", .AttributeValue = "CreateBucket" }} });
            if (events_page.Events.len > 1) return error.InvalidPage;
            for (events_page.Events) |event| if (!eq(u8, event.EventName, "CreateBucket")) return error.WrongEvent;
            std.debug.print("PASS CloudTrail lists and event lookup\n", .{});
        }
        {
            const tagging = aws.tagging;
            const resources = try tagging.getResources(&client, a, .{ .TagFilters = &.{.{ .Key = "zig-missing-tag", .Values = &.{"none"} }}, .ResourcesPerPage = 10 });
            if (resources.ResourceTagMappingList.len != 0) return error.UnexpectedResource;
            _ = try tagging.getTagKeys(&client, a, null);
            const values = try tagging.getTagValues(&client, a, "zig-missing-tag", null);
            if (values.TagValues.len != 0) return error.UnexpectedTag;
            std.debug.print("PASS Tagging resources, keys and values\n", .{});
        }
        {
            const rules = aws.config;
            {
                const recorders = try rules.describeConfigurationRecorders(&client, a, null);
                if (recorders.len != 1 or !eq(u8, recorders[0].name, "default")) return error.WrongRecorder;
                const statuses = try rules.describeConfigurationRecorderStatus(&client, a, &.{recorders[0].name});
                if (statuses.len != 1 or statuses[0].recording) return error.WrongRecordingStatus;
                if ((try rules.describeDeliveryChannels(&client, a, null)).len != 0) return error.UnexpectedChannel;
                try @field(catalog, "config-describe-configuration-recorders").run(&client, a);
                std.debug.print("PASS AWS Config recorder and channels\n", .{});
            }
            try rules.putConfigRule(&client, a, .{ .ConfigRuleName = "zig-demo", .Source = .{ .SourceIdentifier = "S3_BUCKET_VERSIONING_ENABLED" } });
            const results = try rules.describeConfigRules(&client, a, .{ .ConfigRuleNames = &.{"zig-demo"} });
            if (results.ConfigRules.len != 1 or !eq(u8, results.ConfigRules[0].ConfigRuleName, "zig-demo") or !eq(u8, results.ConfigRules[0].Source.SourceIdentifier orelse return error.MissingIdentifier, "S3_BUCKET_VERSIONING_ENABLED")) return error.WrongRule;
            try rules.deleteConfigRule(&client, a, "zig-demo");
            std.debug.print("PASS Config managed rule lifecycle\n", .{});
        }
        {
            const sm = aws.sagemaker;
            const arn = try sm.createModel(&client, a, .{ .ModelName = "zig-demo", .PrimaryContainer = .{ .Image = "123456789012.dkr.ecr.us-east-1.amazonaws.com/demo:latest" }, .ExecutionRoleArn = "arn:aws:iam::123456789012:role/demo" });
            const model = try sm.describeModel(&client, a, "zig-demo");
            if (!eq(u8, arn, model.ModelArn) or !eq(u8, model.ModelName, "zig-demo")) return error.WrongModel;
            const models = try sm.listModels(&client, a, .{ .NameContains = "zig" });
            if (models.Models.len != 1 or !eq(u8, arn, models.Models[0].ModelArn)) return error.MissingModel;
            try sm.deleteModel(&client, a, "zig-demo");
            std.debug.print("PASS SageMaker model lifecycle\n", .{});
        }
        {
            const fh = aws.firehose;
            const arn = try fh.createDeliveryStream(&client, a, "zig-demo", .{ .BucketARN = "arn:aws:s3:::examplebucket", .RoleARN = init.environ_map.get("FIREHOSE_ROLE") orelse return error.MissingFirehoseRole });
            var stream = try fh.describeDeliveryStream(&client, a, "zig-demo");
            for (0..20) |_| {
                if (!eq(u8, stream.DeliveryStreamStatus, "CREATING")) break;
                try init.io.sleep(.fromMilliseconds(250), .awake);
                stream = try fh.describeDeliveryStream(&client, a, "zig-demo");
            }
            if (!eq(u8, stream.DeliveryStreamARN, arn) or !eq(u8, stream.DeliveryStreamStatus, "ACTIVE")) return error.WrongDeliveryStream;
            const listing = try fh.listDeliveryStreams(&client, a, .{});
            if (listing.DeliveryStreamNames.len != 1 or !eq(u8, listing.DeliveryStreamNames[0], "zig-demo")) return error.MissingStream;
            try @field(catalog, "firehose-put-record-batch").run(&client, a);
            std.debug.print("PASS Firehose batch acceptance\n", .{});
            const result = try fh.putRecord(&client, a, "zig-demo", "hello\n");
            if (result.RecordId.len == 0) return error.MissingRecordId;
            {
                try @field(catalog, "firehose-tag-delivery-stream").run(&client, a);
                const tagged = try fh.listTagsForDeliveryStream(&client, a, "zig-demo", null, 50);
                if (tagged.Tags.len != 1 or !eq(u8, tagged.Tags[0].Key, "owner") or !eq(u8, tagged.Tags[0].Value orelse "", "analytics")) return error.BadStreamTag;
                try @field(catalog, "firehose-list-tags-for-delivery-stream").run(&client, a);
                try @field(catalog, "firehose-untag-delivery-stream").run(&client, a);
                if ((try fh.listTagsForDeliveryStream(&client, a, "zig-demo", null, 50)).Tags.len != 0) return error.StreamTagRemains;
                std.debug.print("PASS Firehose tags\n", .{});
            }
            try fh.deleteDeliveryStream(&client, a, "zig-demo");
            std.debug.print("PASS Firehose delivery stream lifecycle and PutRecord\n", .{});
        }
        {
            const cm = aws.cloudmap;
            const creation = try cm.createHttpNamespace(&client, a, .{ .Name = "zig-demo" });
            const op = try waitCloudMap(&client, a, creation);
            const targets = op.Targets orelse return error.MissingTargets;
            const ns = try cm.getNamespace(&client, a, targets.NAMESPACE orelse return error.MissingNamespaceId);
            if (!eq(u8, ns.Name, "zig-demo") or !eq(u8, ns.Type, "HTTP")) return error.WrongNamespace;
            const listing = try cm.listNamespaces(&client, a, .{});
            for (listing.Namespaces) |entry| {
                if (eq(u8, entry.Id, ns.Id)) break;
            } else return error.MissingNamespace;
            const map_services = try cm.listServices(&client, a, init.environ_map.get("TEST_MAP_NS") orelse return error.NoMapNamespace, .{});
            if (map_services.Services.len != 1) return error.MissingMapService;
            const map_service = try cm.getService(&client, a, map_services.Services[0].Id);
            const map_instances = try cm.listInstances(&client, a, map_service.Id, .{});
            if (!eq(u8, map_service.Name, "api") or map_instances.Instances.len != 1 or !eq(u8, map_instances.Instances[0].Id, "worker")) return error.WrongMapInstance;
            if ((try cm.listServices(&client, a, ns.Id, .{})).Services.len != 0) return error.WrongMapFilter;
            try @field(catalog, "cloudmap-list-services").run(&client, a);
            std.debug.print("PASS Cloud Map service and instance inventory\n", .{});
            const deletion = try cm.deleteNamespace(&client, a, ns.Id);
            _ = try waitCloudMap(&client, a, deletion);
            std.debug.print("PASS Cloud Map HTTP namespace lifecycle\n", .{});
        }
        {
            const cc = aws.codecommit;
            const created = try cc.createRepository(&client, a, .{ .repositoryName = "zig-demo" });
            const detail_repo = try cc.getRepository(&client, a, "zig-demo");
            if (!eq(u8, created.repositoryId, detail_repo.repositoryId)) return error.WrongCodeCommitRepository;
            const listing = try cc.listRepositories(&client, a, .{});
            for (listing.repositories) |item| {
                if (eq(u8, item.repositoryId, created.repositoryId)) break;
            } else return error.MissingCodeCommitRepository;
            const branches = try cc.listBranches(&client, a, "zig-source", null);
            if (branches.branches.len != 1) return error.ExpectedBranch;
            const branch = try cc.getBranch(&client, a, "zig-source", branches.branches[0]);
            const commit = try cc.getCommit(&client, a, "zig-source", branch.commitId);
            if (!eq(u8, branch.branchName, "main") or !eq(u8, commit.commitId, branch.commitId) or commit.treeId.len == 0) return error.WrongCommit;
            const batch = try cc.batchGetRepositories(&client, a, &.{ "zig-demo", "zig-missing" });
            if (batch.repositories.len != 1 or !eq(u8, batch.repositories[0].repositoryId, created.repositoryId) or batch.repositoriesNotFound.len != 1 or !eq(u8, batch.repositoriesNotFound[0], "zig-missing")) return error.BadRepositoryBatch;
            try @field(catalog, "codecommit-batch-get-repositories").run(&client, a);
            std.debug.print("PASS CodeCommit metadata batch\n", .{});
            try @field(catalog, "codecommit-list-branches").run(&client, a);
            std.debug.print("PASS CodeCommit branch and commit inventory\n", .{});
            const deleted = try cc.deleteRepository(&client, a, "zig-demo") orelse return error.MissingCodeCommitRepository;
            if (!eq(u8, deleted, created.repositoryId)) return error.WrongCodeCommitRepository;
            std.debug.print("PASS CodeCommit repository lifecycle\n", .{});
        }
        {
            const deploy = aws.codedeploy;
            const id = try deploy.createApplication(&client, a, .{ .applicationName = "zig-demo", .computePlatform = .Lambda });
            const app = try deploy.getApplication(&client, a, "zig-demo");
            if (!eq(u8, id, app.applicationId) or !eq(u8, app.computePlatform, "Lambda")) return error.WrongApplication;
            const apps = try deploy.listApplications(&client, a, null);
            if (apps.applications.len != 1 or !eq(u8, apps.applications[0], "zig-demo")) return error.MissingApplication;
            try deploy.deleteApplication(&client, a, "zig-demo");
            std.debug.print("PASS CodeDeploy application lifecycle\n", .{});
        }
        {
            const cp = aws.codepipeline;
            const action = try cp.createCustomActionType(&client, a, .{ .category = "Build", .provider = "ZigBuild", .version = "1", .inputArtifactDetails = .{ .minimumCount = 1, .maximumCount = 1 }, .outputArtifactDetails = .{ .minimumCount = 0, .maximumCount = 1 } });
            if (!eq(u8, action.id.owner, "Custom") or !eq(u8, action.id.provider, "ZigBuild")) return error.WrongAction;
            const actions = try cp.listActionTypes(&client, a, .{ .actionOwnerFilter = "Custom" });
            if (actions.actionTypes.len != 1 or !eq(u8, actions.actionTypes[0].id.provider, "ZigBuild")) return error.MissingAction;
            try cp.deleteCustomActionType(&client, a, .{ .category = "Build", .provider = "ZigBuild", .version = "1" });
            const pipelines = try cp.listPipelines(&client, a, .{});
            if (pipelines.pipelines.len != 0) return error.UnexpectedPipeline;
            std.debug.print("PASS CodePipeline custom action lifecycle and pipeline list\n", .{});
        }
        {
            const sc = aws.servicecatalog;
            const created = try sc.createPortfolio(&client, a, .{ .DisplayName = "zig-demo", .ProviderName = "Demo", .IdempotencyToken = "zig-demo-1" });
            const portfolio = try sc.describePortfolio(&client, a, created.Id);
            if (!eq(u8, created.ARN, portfolio.ARN) or !eq(u8, portfolio.ProviderName, "Demo")) return error.WrongPortfolio;
            const listing = try sc.listPortfolios(&client, a, .{});
            if (listing.PortfolioDetails.len != 1 or !eq(u8, listing.PortfolioDetails[0].Id, created.Id)) return error.MissingPortfolio;
            try sc.deletePortfolio(&client, a, created.Id);
            std.debug.print("PASS Service Catalog portfolio lifecycle\n", .{});
        }
        {
            const p = aws.personalize;
            const arn = try p.createDatasetGroup(&client, a, .{ .name = "zig-demo" });
            var dataset = try p.describeDatasetGroup(&client, a, arn);
            for (0..20) |_| {
                if (eq(u8, dataset.status, "ACTIVE")) break;
                try init.io.sleep(.fromMilliseconds(250), .awake);
                dataset = try p.describeDatasetGroup(&client, a, arn);
            }
            if (!eq(u8, dataset.status, "ACTIVE") or !eq(u8, dataset.name, "zig-demo")) return error.WrongDatasetGroup;
            const listing = try p.listDatasetGroups(&client, a, .{});
            if (listing.datasetGroups.len != 1 or !eq(u8, listing.datasetGroups[0].datasetGroupArn, arn)) return error.MissingDatasetGroup;
            try p.deleteDatasetGroup(&client, a, arn);
            std.debug.print("PASS Personalize dataset group lifecycle\n", .{});
        }
        {
            const appstream = aws.appstream;
            const stack = try appstream.createStack(&client, a, .{ .Name = "zig-demo", .DisplayName = "Demo" });
            const updated = try appstream.updateStack(&client, a, .{ .Name = stack.Name, .DisplayName = "Updated" });
            if (!eq(u8, updated.Name, "zig-demo")) return error.WrongStack;
            const listing = try appstream.describeStacks(&client, a, .{ .Names = &.{stack.Name} });
            if (listing.Stacks.len != 1 or !eq(u8, listing.Stacks[0].DisplayName orelse return error.MissingDisplayName, "Updated")) return error.StackUpdateFailed;
            try appstream.deleteStack(&client, a, stack.Name);
            std.debug.print("PASS AppStream stack lifecycle\n", .{});
        }
        {
            const resolver = aws.route53resolver;
            const rule = try resolver.createResolverRule(&client, a, .{ .CreatorRequestId = "zig-demo-1", .Name = "zig-demo", .DomainName = "zig.example.com" });
            const retrieved = try resolver.getResolverRule(&client, a, rule.Id);
            if (!eq(u8, retrieved.Arn, rule.Arn) or !eq(u8, retrieved.RuleType, "SYSTEM")) return error.WrongResolverRule;
            const listing = try resolver.listResolverRules(&client, a, .{});
            var found = false;
            for (listing.ResolverRules) |item| {
                if (eq(u8, item.Id, rule.Id)) found = true;
            }
            if (!found) return error.MissingResolverRule;
            const deleted = try resolver.deleteResolverRule(&client, a, rule.Id);
            if (!eq(u8, deleted.Id, rule.Id)) return error.WrongResolverRule;
            std.debug.print("PASS Route 53 Resolver rule lifecycle\n", .{});
        }
        {
            const dax = aws.dax;
            const group = try dax.createParameterGroup(&client, a, .{ .ParameterGroupName = "zig-demo", .Description = "Demo" });
            const groups = try dax.describeParameterGroups(&client, a, .{ .ParameterGroupNames = &.{group.ParameterGroupName} });
            if (groups.ParameterGroups.len != 1 or !eq(u8, groups.ParameterGroups[0].ParameterGroupName, "zig-demo")) return error.WrongParameterGroup;
            _ = try dax.updateParameterGroup(&client, a, "zig-demo", &.{.{ .ParameterName = "query-ttl-millis", .ParameterValue = "60000" }});
            const params = try dax.describeParameters(&client, a, .{ .ParameterGroupName = "zig-demo" });
            var found = false;
            for (params.Parameters) |item| {
                if (eq(u8, item.ParameterName, "query-ttl-millis") and eq(u8, item.ParameterValue orelse continue, "60000")) found = true;
            }
            if (!found) return error.MissingCacheSetting;
            try dax.deleteParameterGroup(&client, a, "zig-demo");
            std.debug.print("PASS DAX parameter group lifecycle and TTL update\n", .{});
        }
        {
            const ws = aws.workspaces;
            const id = try ws.createIpGroup(&client, a, .{ .GroupName = "zig-demo", .UserRules = &.{.{ .ipRule = "192.0.2.0/24" }} });
            try ws.updateRulesOfIpGroup(&client, a, id, &.{.{ .ipRule = "198.51.100.0/24" }});
            const listing = try ws.describeIpGroups(&client, a, .{ .GroupIds = &.{id} });
            if (listing.Result.len != 1 or !eq(u8, listing.Result[0].groupId, id)) return error.WrongIpGroup;
            const updated = listing.Result[0].userRules;
            if (updated.len != 1 or !eq(u8, updated[0].ipRule, "198.51.100.0/24")) return error.IpRuleUpdateFailed;
            try ws.deleteIpGroup(&client, a, id);
            std.debug.print("PASS WorkSpaces IP group lifecycle and rule replacement\n", .{});
        }
        {
            const rs = aws.redshiftserverless;
            const ns = try rs.createNamespace(&client, a, .{ .namespaceName = "zig-demo" });
            const stored = try rs.getNamespace(&client, a, ns.namespaceName);
            const spaces = try rs.listNamespaces(&client, a, .{});
            if (spaces.namespaces.len != 1 or !eq(u8, stored.namespaceArn, ns.namespaceArn) or !eq(u8, spaces.namespaces[0].namespaceId, ns.namespaceId)) return error.WrongRedshiftNamespace;
            const wg = try rs.createWorkgroup(&client, a, .{ .namespaceName = ns.namespaceName, .workgroupName = "zig-demo" });
            const fetched = try rs.getWorkgroup(&client, a, wg.workgroupName);
            const groups = try rs.listWorkgroups(&client, a, .{});
            if (groups.workgroups.len != 1 or !eq(u8, fetched.namespaceName, ns.namespaceName) or !eq(u8, groups.workgroups[0].workgroupArn, wg.workgroupArn)) return error.WrongRedshiftWorkgroup;
            {
                const data_api = aws.redshiftdata;
                const statement_id = try data_api.executeStatement(&client, a, .{ .Database = "dev", .WorkgroupName = wg.workgroupName, .Sql = "SELECT 1 AS n" });
                var statement = try data_api.describeStatement(&client, a, statement_id);
                for (0..30) |_| {
                    if (eq(u8, statement.Status, "FINISHED")) break;
                    if (eq(u8, statement.Status, "FAILED") or eq(u8, statement.Status, "ABORTED")) return error.StatementFailed;
                    try init.io.sleep(.fromMilliseconds(250), .awake);
                    statement = try data_api.describeStatement(&client, a, statement_id);
                }
                if (!eq(u8, statement.Status, "FINISHED")) return error.StatementTimeout;
                const history = try data_api.listStatements(&client, a, .{ .Status = "ALL" });
                var listed = false;
                for (history.Statements) |entry| {
                    if (eq(u8, entry.Id, statement_id)) listed = true;
                }
                if (!listed) return error.MissingStatement;
                const result = try data_api.getStatementResult(&client, a, statement_id, null);
                if (result.Records.len != 1 or result.Records[0].len != 1 or result.Records[0][0].longValue != 1) return error.WrongQueryResult;
                std.debug.print("PASS Redshift Data SQL and result retrieval\n", .{});
            }
            _ = try rs.deleteWorkgroup(&client, a, wg.workgroupName);
            _ = try rs.deleteNamespace(&client, a, ns.namespaceName);
            std.debug.print("PASS Redshift Serverless namespace and workgroup lifecycle\n", .{});
        }
        {
            const scaling = aws.applicationautoscaling;
            const arn = try scaling.registerScalableTarget(&client, a, .{ .ServiceNamespace = "dynamodb", .ResourceId = "table/ScalingDemo", .ScalableDimension = "dynamodb:table:ReadCapacityUnits", .MinCapacity = 1, .MaxCapacity = 3 });
            const options = scaling.DescribeOptions{ .ServiceNamespace = "dynamodb", .ResourceIds = &.{"table/ScalingDemo"} };
            const page = try scaling.describeScalableTargets(&client, a, options);
            if (arn.len == 0 or page.ScalableTargets.len != 1) return error.MissingScalableTarget;
            const target = page.ScalableTargets[0];
            if (target.MinCapacity != 1 or target.MaxCapacity != 3 or !eq(u8, target.ResourceId, "table/ScalingDemo")) return error.WrongScalableTarget;
            try scaling.deregisterScalableTarget(&client, a, .{ .ServiceNamespace = target.ServiceNamespace, .ResourceId = target.ResourceId, .ScalableDimension = target.ScalableDimension });
            const after = try scaling.describeScalableTargets(&client, a, options);
            if (after.ScalableTargets.len != 0) return error.ScalableTargetStillExists;
            std.debug.print("PASS Application Auto Scaling DynamoDB target lifecycle\n", .{});
        }
        {
            const identity = aws.cognitoidentity;
            const created = try identity.createIdentityPool(&client, a, .{ .IdentityPoolName = "zig-demo" });
            const retrieved = try identity.describeIdentityPool(&client, a, created.IdentityPoolId);
            if (created.AllowUnauthenticatedIdentities or retrieved.AllowUnauthenticatedIdentities or !eq(u8, retrieved.IdentityPoolName, "zig-demo")) return error.WrongIdentityPool;
            const listing = try identity.listIdentityPools(&client, a, .{});
            if (listing.IdentityPools.len != 1 or !eq(u8, listing.IdentityPools[0].IdentityPoolId, created.IdentityPoolId)) return error.MissingIdentityPool;
            try identity.deleteIdentityPool(&client, a, created.IdentityPoolId);
            std.debug.print("PASS Cognito Identity pool lifecycle and guest access default\n", .{});
        }
        {
            const emr = aws.emr;
            const document = "{\"EncryptionConfiguration\":{\"EnableInTransitEncryption\":true,\"InTransitEncryptionConfiguration\":{\"TLSCertificateConfiguration\":{\"CertificateProviderType\":\"PEM\",\"S3Object\":\"s3://examplebucket/certs.zip\"}}}}";
            const created = try emr.createSecurityConfiguration(&client, a, "zig-demo", document);
            const details_emr = try emr.describeSecurityConfiguration(&client, a, created.Name);
            if (!eq(u8, details_emr.SecurityConfiguration, document)) return error.WrongSecurityConfiguration;
            const listing = try emr.listSecurityConfigurations(&client, a, null);
            if (listing.SecurityConfigurations.len != 1 or !eq(u8, listing.SecurityConfigurations[0].Name, "zig-demo")) return error.MissingSecurityConfiguration;
            try emr.deleteSecurityConfiguration(&client, a, created.Name);
            std.debug.print("PASS EMR security configuration lifecycle\n", .{});
        }
        {
            const sso = aws.ssoadmin;
            const instances = try sso.listInstances(&client, a, .{});
            if (instances.Instances.len == 0) return error.MissingInstance;
            const instance = instances.Instances[0];
            std.debug.print("PASS Identity Center ListInstances\n", .{});
            if (eq(u8, instance.InstanceArn, init.environ_map.get("ACCOUNT_INSTANCE_ARN") orelse "")) {
                std.debug.print("SKIP Identity Center permission sets on account instance (covered by loopback)\n", .{});
            } else {
                const created = try sso.createPermissionSet(&client, a, .{ .InstanceArn = instance.InstanceArn, .Name = "zig-demo" });
                const key = sso.Key{ .InstanceArn = instance.InstanceArn, .PermissionSetArn = created.PermissionSetArn };
                const stored = try sso.describePermissionSet(&client, a, key);
                if (!eq(u8, stored.Name, "zig-demo")) return error.WrongPermissionSet;
                const listing = try sso.listPermissionSets(&client, a, .{ .InstanceArn = instance.InstanceArn });
                var found = false;
                for (listing.PermissionSets) |arn| {
                    if (eq(u8, arn, key.PermissionSetArn)) found = true;
                }
                if (!found) return error.MissingPermissionSet;
                try sso.deletePermissionSet(&client, a, key);
                std.debug.print("PASS Identity Center permission set lifecycle\n", .{});
            }
        }
        {
            const store = aws.identitystore;
            const instances = try aws.ssoadmin.listInstances(&client, a, .{});
            if (instances.Instances.len == 0) return error.MissingInstance;
            const store_id = instances.Instances[0].IdentityStoreId;
            const key = try store.createGroup(&client, a, .{ .IdentityStoreId = store_id, .DisplayName = "zig-demo" });
            const group = try store.describeGroup(&client, a, key);
            if (!eq(u8, group.IdentityStoreId, store_id) or !eq(u8, group.DisplayName orelse return error.MissingGroupName, "zig-demo")) return error.WrongIdentityGroup;
            const listing = try store.listGroups(&client, a, .{ .IdentityStoreId = store_id });
            var found = false;
            for (listing.Groups) |item| {
                if (eq(u8, item.GroupId, key.GroupId)) found = true;
            }
            if (!found) return error.MissingIdentityGroup;
            try store.deleteGroup(&client, a, key);
            std.debug.print("PASS Identity Store group lifecycle\n", .{});
        }
        {
            const transfer = aws.transfer;
            const id = try transfer.createServer(&client, a, .{});
            const server = try transfer.describeServer(&client, a, id);
            const protocols = server.Protocols orelse return error.MissingProtocols;
            if (protocols.len != 1 or !eq(u8, protocols[0], "SFTP")) return error.UnexpectedProtocol;
            const listing = try transfer.listServers(&client, a, .{});
            if (listing.Servers.len != 1 or !eq(u8, listing.Servers[0].Arn, server.Arn)) return error.WrongServer;
            try transfer.deleteServer(&client, a, id);
            std.debug.print("PASS Transfer Family SFTP server lifecycle\n", .{});
        }
        {
            const dms = aws.dms;
            const created = try dms.createEndpoint(&client, a, "zig-demo", .{ .BucketName = "examplebucket", .ServiceAccessRoleArn = init.environ_map.get("DMS_ROLE") orelse return error.MissingDmsRole });
            const listing = try dms.describeEndpoints(&client, a, .{ .Filters = &.{.{ .Name = "endpoint-id", .Values = &.{"zig-demo"} }} });
            if (listing.Endpoints.len != 1 or !eq(u8, listing.Endpoints[0].EndpointArn, created.EndpointArn) or !eq(u8, created.EngineName, "s3")) return error.WrongDmsEndpoint;
            _ = try dms.describeReplicationInstances(&client, a, .{});
            _ = try dms.describeReplicationTasks(&client, a, .{});
            const removed = try dms.deleteEndpoint(&client, a, created.EndpointArn);
            if (!eq(u8, removed.EndpointArn, created.EndpointArn)) return error.WrongDmsEndpoint;
            std.debug.print("PASS DMS S3 endpoint lifecycle and replication lists\n", .{});
        }
        {
            const quotas = aws.servicequotas;
            const services_page = try quotas.listServices(&client, a, .{ .MaxResults = 1 });
            const next_page = try quotas.listServices(&client, a, .{ .MaxResults = 1, .NextToken = services_page.NextToken orelse return error.MissingServiceToken });
            if (services_page.Services.len != 1 or next_page.Services.len != 1 or eq(u8, services_page.Services[0].ServiceCode, next_page.Services[0].ServiceCode)) return error.RepeatedService;
            const applied = try quotas.listServiceQuotas(&client, a, .{ .ServiceCode = "ec2", .MaxResults = 1 });
            const defaults = try quotas.listAWSDefaultServiceQuotas(&client, a, .{ .ServiceCode = "ec2", .MaxResults = 1 });
            if (applied.Quotas.len != 1 or defaults.Quotas.len != 1) return error.MissingQuota;
            const current = try quotas.getServiceQuota(&client, a, .{ .ServiceCode = "ec2", .QuotaCode = applied.Quotas[0].QuotaCode });
            const baseline = try quotas.getAWSDefaultServiceQuota(&client, a, .{ .ServiceCode = "ec2", .QuotaCode = defaults.Quotas[0].QuotaCode });
            if (!eq(u8, current.QuotaCode, applied.Quotas[0].QuotaCode) or !eq(u8, baseline.QuotaCode, defaults.Quotas[0].QuotaCode)) return error.WrongQuota;
            std.debug.print("PASS Service Quotas pagination and applied and default quotas\n", .{});
        }
        {
            const pricing = aws.pricing;
            const catalog_page = try pricing.describeServices(&client, a, .{ .ServiceCode = "AmazonEC2" });
            if (catalog_page.Services.len != 1 or !eq(u8, catalog_page.Services[0].ServiceCode, "AmazonEC2")) return error.MissingService;
            const attrs = try pricing.getAttributeValues(&client, a, .{ .ServiceCode = "AmazonEC2", .AttributeName = "instanceType", .MaxResults = 1 });
            if (attrs.AttributeValues.len != 1) return error.MissingAttribute;
            const products = try pricing.getProducts(&client, a, .{ .ServiceCode = "AmazonEC2", .Filters = &.{.{ .Field = "instanceType", .Value = "m5.large" }}, .MaxResults = 1 });
            if (products.PriceList.len != 1) return error.MissingPrice;
            const entry = try std.json.parseFromSliceLeaky(struct { product: struct { attributes: struct { instanceType: S } } }, a, products.PriceList[0], .{ .ignore_unknown_fields = true });
            if (!eq(u8, entry.product.attributes.instanceType, "m5.large")) return error.IncorrectPriceFilter;
            std.debug.print("PASS Pricing services, attributes and filtered products\n", .{});
        }
        {
            const textract = aws.textract;
            const id = try textract.createAdapter(&client, a, .{ .AdapterName = "zig-demo" });
            const updated = try textract.updateAdapter(&client, a, .{ .AdapterId = id, .AdapterName = "zig-updated" });
            const stored = try textract.getAdapter(&client, a, id);
            if (!eq(u8, updated.AdapterId, id) or !eq(u8, stored.AdapterName, "zig-updated") or stored.FeatureTypes.len != 1 or !eq(u8, stored.FeatureTypes[0], "QUERIES")) return error.WrongAdapter;
            const listing = try textract.listAdapters(&client, a, .{});
            if (listing.Adapters.len != 1 or !eq(u8, listing.Adapters[0].AdapterId, id)) return error.MissingAdapter;
            try textract.deleteAdapter(&client, a, id);
            std.debug.print("PASS Textract query adapter lifecycle\n", .{});
        }
        {
            const waf = aws.wafv2;
            const created = try waf.createIPSet(&client, a, .{ .Name = "zig-demo", .Addresses = &.{"192.0.2.0/24"} });
            const key = waf.Key{ .Name = created.Name, .Id = created.Id };
            const before = try waf.getIPSet(&client, a, key);
            const token = try waf.updateIPSet(&client, a, .{ .Name = key.Name, .Id = key.Id, .LockToken = before.LockToken, .Addresses = &.{"198.51.100.0/24"} });
            const after = try waf.getIPSet(&client, a, key);
            if (eq(u8, before.LockToken, token) or !eq(u8, after.LockToken, token) or after.IPSet.Addresses.len != 1 or !eq(u8, after.IPSet.Addresses[0], "198.51.100.0/24")) return error.IpSetUpdateFailed;
            const listing = try waf.listIPSets(&client, a, .{});
            if (listing.IPSets.len != 1 or !eq(u8, listing.IPSets[0].Id, key.Id)) return error.MissingIpSet;
            try waf.deleteIPSet(&client, a, .{ .Name = key.Name, .Id = key.Id, .LockToken = token });
            std.debug.print("PASS WAF IP set lifecycle and lock token rotation\n", .{});
        }
        {
            const nfw = aws.networkfirewall;
            const response = try nfw.createFirewallPolicy(&client, a, .{ .FirewallPolicyName = "zig-demo", .FirewallPolicy = .{ .StatelessDefaultActions = &.{"aws:forward_to_sfe"}, .StatelessFragmentDefaultActions = &.{"aws:forward_to_sfe"} } });
            const arn = response.FirewallPolicyResponse.FirewallPolicyArn;
            const stored = try nfw.describeFirewallPolicy(&client, a, .{ .FirewallPolicyArn = arn });
            const policy = stored.FirewallPolicy orelse return error.MissingFirewallPolicy;
            if (policy.StatelessDefaultActions.len != 1 or !eq(u8, policy.StatelessDefaultActions[0], "aws:forward_to_sfe")) return error.WrongPolicyAction;
            const listing = try nfw.listFirewallPolicies(&client, a, .{});
            if (listing.FirewallPolicies.len != 1 or !eq(u8, listing.FirewallPolicies[0].Arn, arn)) return error.MissingFirewallPolicy;
            const removed = try nfw.deleteFirewallPolicy(&client, a, .{ .FirewallPolicyName = "zig-demo" });
            if (!eq(u8, removed.FirewallPolicyArn, arn)) return error.WrongPolicy;
            std.debug.print("PASS Network Firewall policy lifecycle\n", .{});
        }
        {
            const ds = aws.datasync;
            const role = init.environ_map.get("DATASYNC_ROLE") orelse return error.MissingDataSyncRole;
            const arn = try ds.createLocationS3(&client, a, .{ .S3BucketArn = "arn:aws:s3:::examplebucket", .S3Config = .{ .BucketAccessRoleArn = role }, .Subdirectory = "/demo" });
            const location = try ds.describeLocationS3(&client, a, arn);
            const settings = location.S3Config orelse return error.MissingS3Config;
            if (!eq(u8, settings.BucketAccessRoleArn, role) or !eq(u8, location.LocationUri, "s3://examplebucket/demo/")) return error.WrongLocation;
            const listing = try ds.listLocations(&client, a, .{});
            if (listing.Locations.len != 1 or !eq(u8, listing.Locations[0].LocationArn, arn)) return error.MissingLocation;
            try ds.deleteLocation(&client, a, arn);
            std.debug.print("PASS DataSync S3 location lifecycle\n", .{});
        }
        {
            const fsx = aws.fsx;
            const subnet = init.environ_map.get("FSX_SUBNET") orelse return error.MissingSubnet;
            const created = try fsx.createFileSystem(&client, a, .{ .SubnetId = subnet, .StorageCapacity = 1200 });
            const options = fsx.DescribeOptions{ .FileSystemIds = &.{created.FileSystemId} };
            for (0..30) |_| {
                const page = try fsx.describeFileSystems(&client, a, options);
                if (page.FileSystems.len != 1) return error.MissingFileSystem;
                const fs = page.FileSystems[0];
                if (!eq(u8, fs.FileSystemId, created.FileSystemId) or !eq(u8, fs.FileSystemType, "LUSTRE") or fs.StorageCapacity != 1200 or fs.SubnetIds.len != 1 or !eq(u8, fs.SubnetIds[0], subnet)) return error.WrongFileSystem;
                if (eq(u8, fs.Lifecycle, "AVAILABLE")) break;
                try init.io.sleep(.fromMilliseconds(250), .awake);
            } else return error.FileSystemTimeout;
            const deletion = try fsx.deleteFileSystem(&client, a, .{ .FileSystemId = created.FileSystemId });
            if (!eq(u8, deletion.FileSystemId, created.FileSystemId)) return error.WrongFileSystem;
            std.debug.print("PASS FSx for Lustre scratch file system lifecycle\n", .{});
        }
        {
            const dx = aws.directconnect;
            const locations = try dx.describeLocations(&client, a);
            if (locations.locations.len == 0) return error.MissingDxLocations;
            _ = try dx.describeConnections(&client, a, .{});
            _ = try dx.describeVirtualInterfaces(&client, a, .{});
            const gateway = try dx.createDirectConnectGateway(&client, a, .{ .directConnectGatewayName = "zig-demo", .amazonSideAsn = 64512 });
            const listing = try dx.describeDirectConnectGateways(&client, a, .{ .directConnectGatewayId = gateway.directConnectGatewayId });
            if (listing.directConnectGateways.len != 1 or listing.directConnectGateways[0].amazonSideAsn != 64512 or !eq(u8, listing.directConnectGateways[0].directConnectGatewayName, "zig-demo")) return error.WrongDxGateway;
            const removed = try dx.deleteDirectConnectGateway(&client, a, gateway.directConnectGatewayId);
            if (!eq(u8, removed.directConnectGatewayId, gateway.directConnectGatewayId)) return error.WrongDxGateway;
            std.debug.print("PASS Direct Connect gateway lifecycle and inventory\n", .{});
        }
        {
            const ga = aws.globalaccelerator;
            const created = try ga.createAccelerator(&client, a, .{ .Name = "zig-demo", .IdempotencyToken = "zig-demo-1" });
            const arn_ga = created.AcceleratorArn;
            const detail = try ga.describeAccelerator(&client, a, arn_ga);
            if (!eq(u8, detail.Name, "zig-demo") or detail.Enabled or !eq(u8, detail.AcceleratorArn, arn_ga)) return error.WrongAccelerator;
            const accelerators = try ga.listAccelerators(&client, a, .{ .MaxResults = 10 });
            for (accelerators.Accelerators) |item| {
                if (eq(u8, item.AcceleratorArn, arn_ga)) break;
            } else return error.MissingAccelerator;
            try ga.deleteAccelerator(&client, a, arn_ga);
            std.debug.print("PASS Global Accelerator lifecycle\n", .{});
        }
        {
            const budgets = aws.budgets;
            const owner = try aws.sts.getCallerIdentity(&client, a);
            try budgets.createBudget(&client, a, owner.account, .{ .BudgetName = "zig-demo", .BudgetLimit = .{ .Amount = "25", .Unit = "USD" } });
            const budget = try budgets.describeBudget(&client, a, owner.account, "zig-demo");
            const limit = budget.BudgetLimit orelse return error.MissingBudgetLimit;
            if (!eq(u8, budget.BudgetName, "zig-demo") or !eq(u8, budget.TimeUnit, "MONTHLY") or !eq(u8, budget.BudgetType, "COST") or !eq(u8, limit.Unit, "USD") or try std.fmt.parseFloat(f64, limit.Amount) != 25) return error.WrongBudget;
            const listed_budgets = try budgets.describeBudgets(&client, a, owner.account, .{ .MaxResults = 20 });
            for (listed_budgets.Budgets) |item| {
                if (eq(u8, item.BudgetName, budget.BudgetName)) break;
            } else return error.MissingBudget;
            try budgets.deleteBudget(&client, a, owner.account, budget.BudgetName);
            std.debug.print("PASS Budgets monthly cost lifecycle\n", .{});
        }
        {
            const links = aws.codeconnections;
            const connection_arn = try links.createConnection(&client, a, .{ .ConnectionName = "zig-demo", .ProviderType = "GitHub" });
            const connection = try links.getConnection(&client, a, connection_arn);
            if (!eq(u8, connection.ConnectionName, "zig-demo") or !eq(u8, connection.ConnectionStatus, "PENDING") or !eq(u8, connection.ProviderType orelse "", "GitHub")) return error.WrongConnection;
            const items = try links.listConnections(&client, a, .{ .ProviderTypeFilter = "GitHub", .MaxResults = 10 });
            for (items.Connections) |item| {
                if (eq(u8, item.ConnectionArn, connection_arn)) break;
            } else return error.MissingConnection;
            try @field(catalog, "codeconnections-list-connections").run(&client, a);
            try links.deleteConnection(&client, a, connection_arn);
            std.debug.print("PASS CodeConnections pending GitHub connection lifecycle\n", .{});
        }
        {
            const directory = aws.directoryservice;
            const directory_id = init.environ_map.get("TEST_DIRECTORY") orelse return error.MissingDirectory;
            const inventory = try directory.describeDirectories(&client, a, .{ .DirectoryIds = &.{directory_id} });
            if (inventory.DirectoryDescriptions.len != 1 or !eq(u8, inventory.DirectoryDescriptions[0].DirectoryId, directory_id) or !eq(u8, inventory.DirectoryDescriptions[0].Name, "zig.example.com")) return error.WrongDirectory;
            const limits = try directory.getDirectoryLimits(&client, a);
            if (limits.CloudOnlyDirectoriesLimit == 0) return error.MissingDirectoryLimits;
            const subscriptions = try directory.listLogSubscriptions(&client, a, .{ .DirectoryId = directory_id });
            if (subscriptions.LogSubscriptions.len != 0) return error.UnexpectedSubscription;
            try @field(catalog, "directoryservice-describe-directories").run(&client, a);
            std.debug.print("PASS Directory Service directory lookup, limits and log subscriptions\n", .{});
        }
        {
            const ssm = aws.ssm;
            const flag = "/zig-demo/feature-flag";
            try @field(catalog, "ssm-put-parameter").run(&client, a);
            const version = try ssm.putParameter(&client, a, .{ .Name = flag, .Value = "off", .Type = .String, .Overwrite = true });
            if (version != 2 or !eq(u8, try ssm.getParameter(&client, a, flag, false), "off")) return error.BadParameterUpdate;
            const history = try ssm.getParameterHistory(&client, a, flag, .{});
            if (history.Parameters.len != 2 or history.Parameters[0].Version + history.Parameters[1].Version != 3) return error.InvalidFlagHistory;
            try @field(catalog, "ssm-get-parameter-history").run(&client, a);
            const endpoint = "/zig-demo/endpoint";
            const batch = try ssm.getParameters(&client, a, &.{ endpoint, flag }, false);
            if (batch.Parameters.len != 1 or !eq(u8, batch.Parameters[0].Name, flag) or !eq(u8, batch.Parameters[0].Value, "off") or batch.InvalidParameters.len != 1 or !eq(u8, batch.InvalidParameters[0], endpoint)) return error.BadParameterBatch;
            _ = try ssm.putParameter(&client, a, .{ .Name = endpoint, .Value = "localhost", .Type = .String });
            try @field(catalog, "ssm-get-parameters").run(&client, a);
            try ssm.deleteParameter(&client, a, endpoint);
            std.debug.print("PASS SSM batch lookup\n", .{});
            try @field(catalog, "ssm-delete-parameter").run(&client, a);
            if ((try ssm.getParametersByPath(&client, a, "/zig-demo", false)).len != 0) return error.ParameterStillExists;
            std.debug.print("PASS SSM parameter creation, update and removal\n", .{});
        }
        {
            const plans = aws.autoscalingplans;
            const version = try @field(catalog, "autoscalingplans-create-scaling-plan").create(&client, a);
            const plan = for (0..80) |_| {
                const result = try plans.describeScalingPlans(&client, a, .{ .ScalingPlanNames = &.{"zig-demo"} });
                if (result.ScalingPlans.len != 1 or result.ScalingPlans[0].ScalingPlanVersion != version) return error.WrongScalingPlan;
                const current = result.ScalingPlans[0];
                if (eq(u8, current.StatusCode, "Active")) break current;
                if (!eq(u8, current.StatusCode, "CreationInProgress")) return error.ScalingPlanCreationFailed;
                try init.io.sleep(.fromMilliseconds(250), .awake);
            } else return error.ScalingPlanCreationTimeout;
            const tracked = try plans.describeScalingPlanResources(&client, a, .{ .ScalingPlanName = plan.ScalingPlanName, .ScalingPlanVersion = plan.ScalingPlanVersion });
            if (tracked.ScalingPlanResources.len != 1 or !eq(u8, tracked.ScalingPlanResources[0].ResourceId, "service/demo/api")) return error.WrongScalingResource;
            try @field(catalog, "autoscalingplans-describe-scaling-plans").run(&client, a);
            try plans.deleteScalingPlan(&client, a, plan.ScalingPlanName, version);
            std.debug.print("PASS Auto Scaling Plans ECS target tracking lifecycle\n", .{});
        }
        {
            const public_registry = aws.ecrpublic;
            const created = try public_registry.createRepository(&client, a, "zig-demo");
            const found = try public_registry.describeRepositories(&client, a, .{ .repositoryNames = &.{created.repositoryName} });
            if (found.repositories.len != 1 or !eq(u8, found.repositories[0].repositoryArn, created.repositoryArn) or created.repositoryUri.len == 0) return error.WrongPublicRepository;
            const details = try public_registry.describeImages(&client, a, .{ .repositoryName = created.repositoryName });
            if (details.imageDetails.len != 0) return error.UnexpectedPublicImage;
            try @field(catalog, "ecrpublic-describe-repositories").run(&client, a);
            const removed = try public_registry.deleteRepository(&client, a, created.repositoryName);
            if (!eq(u8, removed.repositoryArn, created.repositoryArn)) return error.WrongPublicDeletion;
            std.debug.print("PASS ECR Public repository lifecycle and image inventory\n", .{});
        }
        {
            const streams = aws.dynamodbstreams;
            const changes = try streams.listStreams(&client, a, .{ .TableName = "Example" });
            if (changes.Streams.len != 1) return error.ExpectedChangeStream;
            const stream_details = try streams.describeStream(&client, a, .{ .StreamArn = changes.Streams[0].StreamArn });
            if (!eq(u8, stream_details.TableName, "Example") or !eq(u8, stream_details.StreamViewType, "KEYS_ONLY") or stream_details.Shards.len == 0) return error.BadChangeStream;
            _ = try aws.dynamodb.putItem(&client, a, .{ .TableName = "Example", .Item = .{ .pk = .{ .S = "stream-test" } } });
            var saw_insert = false;
            for (stream_details.Shards) |shard| {
                const iterator = try streams.getShardIterator(&client, a, stream_details.StreamArn, shard.ShardId, .TRIM_HORIZON);
                const batch = try streams.getRecords(&client, a, iterator, 100);
                for (batch.Records) |change| {
                    if (!eq(u8, change.eventName, "INSERT")) continue;
                    const keys = change.dynamodb.Keys orelse continue;
                    const pk = keys.object.get("pk") orelse continue;
                    const value = pk.object.get("S") orelse continue;
                    if (eq(u8, value.string, "stream-test") and change.dynamodb.SequenceNumber.len != 0) saw_insert = true;
                }
            }
            if (!saw_insert) return error.ExpectedStreamInsert;
            _ = try aws.dynamodb.deleteItem(&client, a, .{ .TableName = "Example", .Key = .{ .pk = .{ .S = "stream-test" } } });
            try @field(catalog, "dynamodbstreams-get-records").run(&client, a);
            std.debug.print("PASS DynamoDB stream records\n", .{});
            try @field(catalog, "dynamodbstreams-describe-stream").run(&client, a);
            std.debug.print("PASS DynamoDB Streams inventory\n", .{});
            try @field(catalog, "dynamodb-create-table").run(&client, a);
            const table_info = try aws.dynamodb.describeTable(&client, a, "zig-order-demo");
            if (table_info.KeySchema.len != 2 or !eq(u8, table_info.KeySchema[0].KeyType, "HASH") or !eq(u8, table_info.KeySchema[1].KeyType, "RANGE") or !eq(u8, table_info.KeySchema[1].AttributeName, "sk")) return error.BadTableKeys;
            const order_batch = try aws.dynamodb.batchGetItem(&client, a, .{ .RequestItems = .{ .@"zig-order-demo" = .{ .Keys = .{ .{ .pk = .{ .S = "order-42" }, .sk = .{ .N = "1" } }, .{ .pk = .{ .S = "order-42" }, .sk = .{ .N = "2" } } }, .ConsistentRead = true } } });
            const lines = order_batch.Responses.map.get("zig-order-demo") orelse return error.NoOrderBatch;
            if (order_batch.needsRetry() or lines.len != 1) return error.BadOrderBatch;
            try @field(catalog, "dynamodb-batch-get-item").run(&client, a);
            std.debug.print("PASS DynamoDB batch reads\n", .{});
            const removed_table = try aws.dynamodb.deleteTable(&client, a, table_info.TableName);
            if (!eq(u8, removed_table.TableName, table_info.TableName)) return error.WrongTableDeleted;
            std.debug.print("PASS DynamoDB on-demand orders table lifecycle\n", .{});
        }
        {
            const rs = aws.redshift;
            const warehouses = try rs.describeClusters(&client, a, .{ .name = "zig-demo" });
            if (warehouses.items.len != 1 or !eq(u8, warehouses.items[0].node_type, "dc2.large")) return error.BadWarehouse;
            const networks = try rs.describeClusterSubnetGroups(&client, a, .{ .name = warehouses.items[0].subnet_group orelse return error.NoSubnetGroup });
            if (networks.items.len != 1 or networks.items[0].vpc_id == null) return error.MissingWarehouseVpc;
            const families = try rs.describeClusterParameterGroups(&client, a, .{});
            if (families.items.len == 0) return error.MissingParameterFamily;
            try @field(catalog, "redshift-describe-clusters").run(&client, a);
            std.debug.print("PASS Redshift inventory\n", .{});
            const rds = aws.rds;
            const dbs = try rds.describeDBInstances(&client, a, .{ .instance_id = "zig-demo" });
            if (dbs.items.len != 1 or !eq(u8, dbs.items[0].id, "zig-demo") or !eq(u8, dbs.items[0].engine, "postgres")) return error.BadDatabase;
            const db_clusters = try rds.describeDBClusters(&client, a, .{ .cluster_id = "zig-cluster" });
            if (db_clusters.items.len != 1 or !eq(u8, db_clusters.items[0].id, "zig-cluster")) return error.BadCluster;
            const snapshots = try rds.describeDBSnapshots(&client, a, .{ .instance_id = dbs.items[0].id });
            for (snapshots.items) |snap| {
                if (eq(u8, snap.id, "zig-snapshot") and eq(u8, snap.instance_id, dbs.items[0].id)) break;
            } else return error.BadSnapshot;
            const db_network = try aws.rds.describeDBSubnetGroups(&client, a, .{ .name = "default" });
            if (db_network.items.len != 1 or !eq(u8, db_network.items[0].name, "default") or db_network.items[0].vpc_id.len == 0) return error.BadDbNetwork;
            try @field(catalog, "rds-describe-db-subnet-groups").run(&client, a);
            try @field(catalog, "rds-describe-db-instances").run(&client, a);
            std.debug.print("PASS RDS instances, clusters and snapshots\n", .{});
        }
        {
            const cache = aws.elasticache;
            const groups = try cache.describeReplicationGroups(&client, a, .{ .group_id = "zig-demo" });
            if (groups.items.len != 1 or !eq(u8, groups.items[0].id, "zig-demo")) return error.MissingReplicationGroup;
            const clusters = try cache.describeCacheClusters(&client, a, .{ .max_records = 20 });
            if (clusters.items.len != 1 or !eq(u8, clusters.items[0].replication_group_id orelse "", groups.items[0].id)) return error.WrongCacheGroup;
            const subnets = try cache.describeCacheSubnetGroups(&client, a, .{ .name = "zig-subnets" });
            if (subnets.items.len != 1 or !eq(u8, subnets.items[0].name, "zig-subnets") or subnets.items[0].vpc_id == null) return error.MissingCacheSubnetGroup;
            const configs = try cache.describeCacheParameterGroups(&client, a, .{ .name = "zig-params" });
            if (configs.items.len != 1 or !eq(u8, configs.items[0].family, "redis7")) return error.MissingCacheConfig;
            const params = try cache.describeCacheParameters(&client, a, .{ .group = configs.items[0].name, .max_records = 20 });
            // The first page has 18 common and two node-specific parameters.
            if (params.items.len != 18 or params.marker == null) return error.ExpectedCacheParameters;
            const more = try cache.describeCacheParameters(&client, a, .{ .group = configs.items[0].name, .max_records = 20, .marker = params.marker });
            if (more.items.len == 0 or eq(u8, more.items[0].name, params.items[0].name)) return error.RepeatedCacheParameters;
            try @field(catalog, "elasticache-describe-cache-parameters").run(&client, a);
            std.debug.print("PASS ElastiCache parameter groups\n", .{});
            try @field(catalog, "elasticache-describe-cache-clusters").run(&client, a);
            std.debug.print("PASS ElastiCache clusters, replication groups and subnet groups\n", .{});
        }
        {
            const cf = aws.cloudformation;
            const stacks = try cf.listStacks(&client, a, null);
            for (stacks.items) |item| {
                if (eq(u8, item.name, "zig-demo")) break;
            } else return error.StackMissing;
            const stack_id = for (0..40) |_| {
                const detail = try cf.describeStacks(&client, a, "zig-demo", null);
                if (detail.items.len != 1) return error.WrongStack;
                if (eq(u8, detail.items[0].status, "CREATE_COMPLETE")) break detail.items[0].id orelse return error.MissingStackId;
                try init.io.sleep(.fromMilliseconds(250), .awake);
            } else return error.StackCreationTimeout;
            const stack_resources = try cf.listStackResources(&client, a, stack_id, null);
            if (stack_resources.items.len != 1 or !eq(u8, stack_resources.items[0].logical_id, "Jobs") or !eq(u8, stack_resources.items[0].resource_type, "AWS::SQS::Queue")) return error.WrongStackResource;
            const stack_events = try cf.describeStackEvents(&client, a, stack_id, null);
            if (stack_events.items.len == 0 or !eq(u8, stack_events.items[0].stack_id, stack_id)) return error.WrongStackEvent;
            const job_detail = try cf.describeStackResource(&client, a, stack_id, stack_resources.items[0].logical_id);
            if (!eq(u8, job_detail.resource.logical_id, "Jobs") or !eq(u8, job_detail.resource.status, "CREATE_COMPLETE") or job_detail.last_updated.len == 0) return error.BadResourceDetail;
            try @field(catalog, "cloudformation-describe-stack-resource").run(&client, a);
            std.debug.print("PASS CloudFormation resource detail\n", .{});
            try @field(catalog, "cloudformation-describe-stacks").run(&client, a);
            std.debug.print("PASS CloudFormation stacks, resources and events\n", .{});
        }
        {
            const eb = aws.elasticbeanstalk;
            const applications = try eb.describeApplications(&client, a, "zig-demo");
            if (applications.len != 1 or !eq(u8, applications[0].name, "zig-demo")) return error.MissingBeanstalkApp;
            const versions = try eb.describeApplicationVersions(&client, a, .{ .application = applications[0].name });
            if (versions.items.len != 1 or !eq(u8, versions.items[0].label, "v1")) return error.BadApplicationVersion;
            const environments = try eb.describeEnvironments(&client, a, .{ .application = applications[0].name });
            if (environments.items.len != 1 or !eq(u8, environments.items[0].name, "zig-test") or !eq(u8, environments.items[0].version orelse "", versions.items[0].label)) return error.BadEnvironment;
            const platforms = try eb.listAvailableSolutionStacks(&client, a);
            const current_platform = environments.items[0].solution_stack orelse return error.MissingStackName;
            for (platforms) |platform| {
                if (eq(u8, platform.name, current_platform) and platform.file_types.len != 0) break;
            } else return error.MissingPlatform;
            try @field(catalog, "elasticbeanstalk-list-available-solution-stacks").run(&client, a);
            std.debug.print("PASS Beanstalk solution stacks\n", .{});
            try @field(catalog, "elasticbeanstalk-describe-applications").run(&client, a);
            std.debug.print("PASS Elastic Beanstalk application versions and deployments\n", .{});
        }
        {
            const ses = aws.ses;
            try @field(catalog, "ses-create-template").run(&client, a);
            const senders = try ses.listIdentities(&client, a, .{});
            if (senders.items.len != 1 or !eq(u8, senders.items[0], "demo@example.com")) return error.BadSender;
            const states = try ses.getIdentityVerificationAttributes(&client, a, senders.items);
            if (states.len != 1 or !eq(u8, states[0].identity, senders.items[0]) or !(eq(u8, states[0].status, "Pending") or eq(u8, states[0].status, "Success"))) return error.BadSenderStatus;
            try @field(catalog, "ses-get-identity-verification-attributes").run(&client, a);
            std.debug.print("PASS SES verification status\n", .{});
            const templates = try ses.listTemplates(&client, a, .{ .max_items = 20 });
            if (templates.items.len != 1 or !eq(u8, templates.items[0].name, "zig-demo-welcome")) return error.MissingEmailTemplate;
            const quota = try ses.getSendQuota(&client, a);
            if (quota.max_24_hour_send <= 0 or quota.max_send_rate <= 0 or quota.sent_last_24_hours != 0) return error.BadQuota;
            try ses.deleteTemplate(&client, a, templates.items[0].name);
            if ((try ses.listTemplates(&client, a, .{})).items.len != 0) return error.TemplateStillExists;
            std.debug.print("PASS SES template lifecycle and sending quota\n", .{});
        }
        {
            const dns = aws.route53;
            const zone = try dns.getHostedZone(&client, a, init.environ_map.get("TEST_ZONE_ID") orelse return error.NoTestZone);
            if (!eq(u8, zone.name, "zig.example.com.")) return error.WrongHostedZone;
            const zones = try dns.listHostedZones(&client, a, .{});
            for (zones.items) |item| {
                if (eq(u8, item.id, zone.id)) break;
            } else return error.MissingHostedZone;
            const ns_page = try dns.listResourceRecordSets(&client, a, zone.id, .{ .max_items = 1 });
            const soa_page = try dns.listResourceRecordSets(&client, a, zone.id, .{ .max_items = 1, .cursor = ns_page.next orelse return error.MissingRecordCursor });
            if (ns_page.items.len != 1 or soa_page.items.len != 1 or eq(u8, ns_page.items[0].record_type, soa_page.items[0].record_type) or soa_page.next != null or ns_page.items[0].values.len == 0) return error.WrongRecordSet;
            const zone_tags = try dns.listTagsForResource(&client, a, .{ .hostedzone = zone.id });
            if (zone_tags.len != 1 or !eq(u8, zone_tags[0].key, "owner") or !eq(u8, zone_tags[0].value orelse "", "network")) return error.BadZoneTags;
            try @field(catalog, "route53-list-tags-for-resource").run(&client, a);
            std.debug.print("PASS Route 53 zone tags\n", .{});
            try @field(catalog, "route53-list-hosted-zones").run(&client, a);
            std.debug.print("PASS Route 53 hosted zones and compound record cursor\n", .{});
        }
        {
            var options = aws.s3.ListOptions{ .region = client.region, .prefix = "examplebucket", .max_buckets = 1 };
            const buckets = try aws.s3.listBuckets(&client, a, options);
            options.continuation_token = buckets.next_token orelse return error.MissingBucketCursor;
            const more = try aws.s3.listBuckets(&client, a, options);
            if (buckets.items.len != 1 or more.items.len != 1 or more.next_token != null) return error.WrongBucketCount;
            const standard = try aws.s3.Bucket.init(&client, a, buckets.items[0].name);
            const versioned = try aws.s3.Bucket.init(&client, a, more.items[0].name);
            if (!eq(u8, try standard.getBucketLocation(a), client.region)) return error.WrongBucketLocation;
            {
                const bucket_tags = try standard.getBucketTagging(a);
                const object_tags = try standard.getObjectTagging(a, "demo/report.txt");
                if (bucket_tags.len != 1 or object_tags.len != 1 or !eq(u8, bucket_tags[0].key, "team") or !eq(u8, object_tags[0].value, "demo")) return error.WrongS3Tags;
                if ((try versioned.getBucketTagging(a)).len != 0) return error.UnexpectedBucketTags;
                try @field(catalog, "s3-get-bucket-tagging").run(&client, a);
                std.debug.print("PASS S3 bucket and object tags\n", .{});
            }
            if ((try standard.getBucketVersioning(a)).status != .unversioned or (try versioned.getBucketVersioning(a)).status != .enabled) return error.WrongVersioning;
            try @field(catalog, "s3-list-buckets").run(&client, a);
            std.debug.print("PASS S3 bucket pagination, location and versioning\n", .{});
            // The other calls reach the emulator through the test transport and keep the AWS host.
            client.endpoint = try std.fmt.allocPrint(a, "https://localhost:{d}", .{config.port});
            defer client.endpoint = null;
            const direct = try aws.s3.Bucket.init(&client, a, buckets.items[0].name);
            try direct.putBytes(a, "zig/endpoint test.txt", "hello", .{});
            if (!eq(u8, try direct.getObject(a, "zig/endpoint test.txt"), "hello")) return error.WrongObject;
            const signed = try direct.presignDownload(a, "zig/endpoint test.txt", .{ .expires_s = 60 });
            var downloaded: std.Io.Writer.Allocating = .init(a);
            const fetched = try client.http.fetch(.{ .location = .{ .url = signed }, .response_writer = &downloaded.writer });
            if (fetched.status != .ok or !eq(u8, downloaded.written(), "hello")) return error.WrongSignedDownload;
            try direct.deleteObject(a, "zig/endpoint test.txt");
            _ = try aws.sts.getCallerIdentity(&client, a);
            std.debug.print("PASS Custom endpoint for S3 and STS\n", .{});
        }
        {
            const cloudfront = aws.cloudfront;
            const id_cf = init.environ_map.get("TEST_DISTRIBUTION") orelse return error.MissingDistribution;
            const distributions = try cloudfront.listDistributions(&client, a, .{});
            if (distributions.items.len != 1 or !eq(u8, distributions.items[0].id, id_cf)) return error.WrongDistribution;
            const detail = try cloudfront.getDistribution(&client, a, id_cf);
            const policy_id = detail.default_cache_policy_id orelse return error.NoCachePolicy;
            if (!eq(u8, policy_id, distributions.items[0].default_cache_policy_id orelse "")) return error.BadCacheBehavior;
            const cached = try cloudfront.getCachePolicy(&client, a, policy_id);
            if (!eq(u8, cached.name, "Managed-CachingOptimized") or cached.default_ttl != 86400) return error.BadCachePolicy;
            const managed = try cloudfront.listCachePolicies(&client, a, .{ .kind = .managed, .max_items = 1 });
            const more_policies = try cloudfront.listCachePolicies(&client, a, .{ .kind = .managed, .max_items = 1, .marker = managed.next_marker orelse return error.MissingPolicyCursor });
            if (managed.items.len != 1 or more_policies.items.len != 1 or eq(u8, managed.items[0].id, more_policies.items[0].id)) return error.BadPolicyPage;
            const invalidations = try cloudfront.listInvalidations(&client, a, id_cf, .{});
            if (invalidations.items.len != 1) return error.MissingInvalidation;
            const change = try cloudfront.getInvalidation(&client, a, id_cf, invalidations.items[0].id);
            if (change.paths.len != 2 or !eq(u8, change.summary.id, invalidations.items[0].id)) return error.BadInvalidation;
            try @field(catalog, "cloudfront-get-invalidation").run(&client, a);
            std.debug.print("PASS CloudFront invalidations\n", .{});
            try @field(catalog, "cloudfront-list-distributions").run(&client, a);
            std.debug.print("PASS CloudFront distributions and managed cache policies\n", .{});
        }
        {
            const ca = aws.codeartifact;
            const artifact_domains = try ca.listDomains(&client, a, .{});
            if (artifact_domains.domains.len != 1) return error.ExpectedArtifactDomain;
            const space = artifact_domains.domains[0];
            const packages = try ca.listRepositoriesInDomain(&client, a, space.name, space.owner, .{});
            if (packages.repositories.len != 2) return error.ExpectedPackageRepositories;
            const package_repo = try ca.describeRepository(&client, a, space.name, space.owner, "packages");
            if (package_repo.upstreams.len != 1 or !eq(u8, package_repo.upstreams[0].repositoryName, "shared")) return error.BadUpstream;
            try @field(catalog, "codeartifact-describe-repository").run(&client, a);
            std.debug.print("PASS CodeArtifact upstreams\n", .{});
            const organization = try aws.organizations.describeOrganization(&client, a);
            if (!std.mem.startsWith(u8, organization.Id, "o-") or organization.MasterAccountId.len != 12 or !std.mem.endsWith(u8, organization.Arn, organization.Id)) return error.BadOrganization;
            try @field(catalog, "organizations-describe-organization").run(&client, a);
            const first_regions = try aws.account.listRegions(&client, a, .{ .MaxResults = 2 });
            const more_regions = try aws.account.listRegions(&client, a, .{ .MaxResults = 2, .NextToken = first_regions.NextToken orelse return error.MissingRegionToken });
            if (first_regions.Regions.len != 2 or more_regions.Regions.len == 0 or eq(u8, more_regions.Regions[0].RegionName, first_regions.Regions[0].RegionName)) return error.InvalidRegionPage;
            const opt = try aws.account.getRegionOptStatus(&client, a, first_regions.Regions[0].RegionName);
            if (!eq(u8, opt.RegionOptStatus, first_regions.Regions[0].RegionOptStatus)) return error.WrongOptStatus;
            try @field(catalog, "account-get-account-information").run(&client, a);
            try @field(catalog, "account-get-region-opt-status").run(&client, a);
            try @field(catalog, "account-list-regions").run(&client, a);
            const korean = try aws.polly.describeVoices(&client, a, "ko-KR", null);
            if (korean.Voices.len == 0 or !eq(u8, korean.Voices[0].LanguageCode, "ko-KR") or korean.Voices[0].SupportedEngines.len == 0) return error.BadKoreanVoice;
            try @field(catalog, "polly-describe-voices").run(&client, a);
            try @field(catalog, "polly-list-lexicons").run(&client, a);
            const detectors = try aws.guardduty.listDetectors(&client, a, .{});
            if (detectors.detectorIds.len != 1) return error.ExpectedDetector;
            const detector_info = try aws.guardduty.getDetector(&client, a, detectors.detectorIds[0]);
            if (!eq(u8, detector_info.status, "ENABLED")) return error.ExpectedEnabledDetector;
            try @field(catalog, "guardduty-list-detectors").run(&client, a);
            try @field(catalog, "guardduty-get-detector").run(&client, a);
            const macie_session = try aws.macie2.getMacieSession(&client, a);
            const macie_discovery = try aws.macie2.getAutomatedDiscoveryConfiguration(&client, a);
            if (!eq(u8, macie_session.status, "ENABLED") or !eq(u8, macie_discovery.status, "DISABLED") or macie_discovery.enabledFor(macie_session)) return error.BadMacieStatus;
            try @field(catalog, "macie2-get-macie-session").run(&client, a);
            try @field(catalog, "macie2-get-automated-discovery-configuration").run(&client, a);
            const subscriptions_page = try aws.securityhub.getEnabledStandards(&client, a, .{});
            if (subscriptions_page.StandardsSubscriptions.len == 0) return error.NoStandards;
            const standards_page = try aws.securityhub.describeStandards(&client, a, .{});
            var known_standard = false;
            for (standards_page.Standards) |standard| {
                if (eq(u8, standard.StandardsArn, subscriptions_page.StandardsSubscriptions[0].StandardsArn)) known_standard = true;
            }
            if (!known_standard) return error.UnknownStandard;
            try @field(catalog, "securityhub-describe-hub").run(&client, a);
            try @field(catalog, "securityhub-describe-standards").run(&client, a);
            try @field(catalog, "securityhub-get-enabled-standards").run(&client, a);
            const analyzers_page = try aws.accessanalyzer.listAnalyzers(&client, a, null);
            if (analyzers_page.analyzers.len != 1) return error.ExpectedAnalyzer;
            const analyzer_info = try aws.accessanalyzer.getAnalyzer(&client, a, analyzers_page.analyzers[0].name);
            if (!eq(u8, analyzer_info.status, "ACTIVE") or !eq(u8, analyzer_info.type, "ACCOUNT")) return error.BadAnalyzer;
            try @field(catalog, "accessanalyzer-list-analyzers").run(&client, a);
            try @field(catalog, "accessanalyzer-get-analyzer").run(&client, a);
            const explorer_page = try aws.resourceexplorer2.listIndexes(&client, a, .{});
            const explorer_info = try aws.resourceexplorer2.getIndex(&client, a);
            if (explorer_page.Indexes.len != 1 or !eq(u8, explorer_page.Indexes[0].Arn, explorer_info.Arn) or !eq(u8, explorer_info.State, "ACTIVE")) return error.BadExplorerIndex;
            if ((try aws.resourceexplorer2.listViews(&client, a, .{})).Views.len == 0) return error.ExpectedExplorerView;
            try @field(catalog, "resourceexplorer2-list-indexes").run(&client, a);
            try @field(catalog, "resourceexplorer2-get-index").run(&client, a);
            try @field(catalog, "resourceexplorer2-list-views").run(&client, a);
            const enrollment_info = try aws.computeoptimizer.getEnrollmentStatus(&client, a);
            if (!eq(u8, enrollment_info.status, "Active")) return error.ExpectedEnrollment;
            const recommendations_page = try aws.computeoptimizer.getRecommendationSummaries(&client, a, .{});
            if (recommendations_page.recommendationSummaries.len == 0 or recommendations_page.recommendationSummaries[0].summaries.len == 0) return error.ExpectedSummaries;
            try @field(catalog, "computeoptimizer-get-enrollment-status").run(&client, a);
            try @field(catalog, "computeoptimizer-get-recommendation-summaries").run(&client, a);
            const offers_page = try aws.savingsplans.describeSavingsPlansOfferings(&client, a, .{ .maxResults = 5 });
            if (offers_page.searchResults.len == 0 or offers_page.searchResults[0].offeringId.len == 0 or offers_page.searchResults[0].durationSeconds == 0) return error.MissingSavingsOffer;
            try @field(catalog, "savingsplans-describe-savings-plans").run(&client, a);
            try @field(catalog, "savingsplans-describe-savings-plans-offerings").run(&client, a);
            {
                const file_app = @field(catalog, "s3-file-roundtrip");
                const cwd = std.Io.Dir.cwd();
                const payload = "s3\x00\xff\n";
                try cwd.writeFile(init.io, .{ .sub_path = "in.bin", .data = payload });
                const paths = &[_][]const u8{ "examplebucket", "in.bin", "out.bin" };
                try file_app.runArgs(&client, a, paths);
                if (file_app.runArgs(&client, a, paths)) |_| return error.Overwritten else |err| if (err != error.PathAlreadyExists) return err;
                for (paths[1..]) |path| if (!eq(u8, payload, try cwd.readFileAlloc(init.io, path, a, .limited(1024)))) return error.BadRoundTrip;
                std.debug.print("PASS S3 binary round trip and exclusive destination\n", .{});
                const test_bucket = try aws.s3.Bucket.init(&client, a, paths[0]);
                if ((try test_bucket.listObjectsV2(a, "zig-roundtrip/")).len != 0) return error.TemporaryObjectRemains;

                const large = try a.alloc(u8, 2 * 5 * 1024 * 1024 + 4096);
                init.io.random(large);
                try cwd.writeFile(init.io, .{ .sub_path = "large.bin", .data = large });
                const large_file = try cwd.openFile(init.io, "large.bin", .{});
                defer large_file.close(init.io);
                const upload_options: aws.s3.Bucket.UploadFileOptions = .{ .part_size = 5 * 1024 * 1024, .once = true, .encryption = .aes256 };
                _ = try test_bucket.uploadFile(a, "multipart/large.bin", large_file, upload_options);
                var stored: std.Io.Writer.Allocating = .init(a);
                try test_bucket.getObjectToWriter(a, "multipart/large.bin", &stored.writer, large.len);
                if (!eq(u8, stored.written(), large)) return error.BadMultipartUpload;
                var digest: [32]u8 = undefined;
                std.crypto.hash.sha2.Sha256.hash(large, &digest, .{});
                const range_options: aws.s3.Bucket.ParallelDownloadOptions = .{ .range_size = 1024 * 1024, .parallel = 8, .expected_sha256 = digest };
                if (try test_bucket.downloadFile(a, "multipart/large.bin", cwd, "ranges.bin", range_options) != large.len) return error.BadDownloadSize;
                if (!eq(u8, try cwd.readFileAlloc(init.io, "ranges.bin", a, .unlimited), large)) return error.BadParallelDownload;
                std.debug.print("PASS S3 parallel range download\n", .{});
                if (!eq(u8, (try test_bucket.headObject(a, "multipart/large.bin")).kind orelse "", "COMPOSITE")) return error.WrongChecksumType;
                if (test_bucket.uploadFile(a, "multipart/large.bin", large_file, upload_options)) |_| return error.Overwritten else |err| if (err != error.Aws or !eq(u8, client.last_error, "PreconditionFailed")) return err;
                try cwd.writeFile(init.io, .{ .sub_path = "empty.bin", .data = "" });
                try @field(catalog, "s3-upload-file").runArgs(&client, a, &.{ paths[0], "multipart/empty.bin", "empty.bin" });
                _ = try test_bucket.getVerifiedObject(a, "multipart/empty.bin", "");
                try @field(catalog, "s3-download-parallel").runArgs(&client, a, &.{ paths[0], "multipart/empty.bin", "ranges-empty.bin" });
                if ((try cwd.statFile(init.io, "ranges-empty.bin", .{})).size != 0) return error.BadDownloadSize;
                try @field(catalog, "s3-multipart-upload").run(&client, a);
                if ((try test_bucket.getObject(a, "demo/multipart.bin")).len != 5 * 1024 * 1024 + 38) return error.BadMultipartSize;
                const aborted = try test_bucket.createMultipartUpload(a, "multipart/aborted.bin", .{});
                _ = try test_bucket.uploadPart(a, "multipart/aborted.bin", aborted, 1, "x");
                try test_bucket.abortMultipartUpload(a, "multipart/aborted.bin", aborted);
                if (test_bucket.uploadPart(a, "multipart/aborted.bin", aborted, 1, "x")) |_| return error.UploadNotAborted else |err| if (err != error.Aws or !eq(u8, client.last_aws_error.?.code, "NoSuchUpload")) return err;
                std.debug.print("PASS S3 multipart round trip, write-once and abort\n", .{});
            }
            {
                const sqs_worker = @field(catalog, "sqs-worker");
                const work_url = try aws.sqs.createQueue(&client, a, "zig-worker");
                const sent_job = try aws.sqs.sendMessage(&client, a, .{ .QueueUrl = work_url, .MessageBody = "ping" });
                const reject = struct {
                    fn once(_: std.mem.Allocator, _: aws.sqs.Message) !void {
                        return error.RetryJob;
                    }
                }.once;
                const outcome = try aws.sqs.processOne(&client, init.gpa, .{ .QueueUrl = work_url, .VisibilityTimeout = 0, .WaitTimeSeconds = 5 }, reject);
                if (outcome != .retry) return error.ExpectedRetry;
                const redelivery = try aws.sqs.receiveMessage(&client, a, .{ .QueueUrl = work_url, .WaitTimeSeconds = 5 });
                if (redelivery.len != 1 or !eq(u8, redelivery[0].MessageId, sent_job.MessageId)) return error.MissingRedelivery;
                try aws.sqs.changeMessageVisibility(&client, a, work_url, redelivery[0].ReceiptHandle, 0);
                try sqs_worker.runArgs(&client, a, &.{ "zig-worker", "1" });
                const attr = try aws.sqs.getQueueAttributes(&client, a, work_url, &.{ "ApproximateNumberOfMessages", "ApproximateNumberOfMessagesNotVisible" });
                if (!eq(u8, attr.map.get("ApproximateNumberOfMessages") orelse "", "0") or !eq(u8, attr.map.get("ApproximateNumberOfMessagesNotVisible") orelse "", "0")) return error.JobNotDeleted;
                try aws.sqs.deleteQueue(&client, a, work_url);
                std.debug.print("PASS worker retry and delete\n", .{});
            }
            {
                const db_app = @field(catalog, "dynamodb-crud");
                const db_args = &[_][]const u8{ "Example", "crud-42" };
                try db_app.runArgs(&client, a, db_args);
                const db_key = .{ .pk = .{ .S = db_args[1] } };
                _ = try aws.dynamodb.putItem(&client, a, .{ .TableName = db_args[0], .Item = .{ .pk = db_key.pk, .demoStage = .{ .S = "existing" } } });
                if (db_app.runArgs(&client, a, db_args)) |_| return error.ExpectedConflict else |err| if (err != error.KeyAlreadyExists) return err;
                const preserved = (try aws.dynamodb.getItem(&client, a, .{ .TableName = db_args[0], .Key = db_key, .ConsistentRead = true })).Item orelse return error.ItemMissing;
                if (!eq(u8, try aws.dynamodb.stringAttribute(preserved, "demoStage") orelse "", "existing")) return error.ItemChanged;
                // An attribute that is missing and one that holds null both match null.
                const Stage = struct { pk: S, demoStage: S, note: ?S = null, level: u32 = 1 };
                const stages: aws.dynamodb.TypedTable(Stage, .{ .partition_key = "pk" }) = .{ .client = &client, .name = db_args[0] };
                const stage: @TypeOf(stages).Key = .{ .pk = db_args[1] };
                try stages.update(a, stage, .{ .note = null }, .{ .note = null, .level = 1 });
                try stages.update(a, stage, .{ .note = "seen" }, .{ .note = null });
                if (stages.update(a, stage, .{ .demoStage = "lost" }, .{ .note = null })) |_| return error.ExpectedConflict else |err| if (err != error.ConditionFailed) return err;
                const noted = try stages.get(a, stage, .{ .consistent = true }) orelse return error.ItemMissing;
                if (!eq(u8, noted.note orelse "", "seen") or !eq(u8, noted.demoStage, "existing")) return error.ItemChanged;
                try stages.delete(a, stage, .{});
                if (stages.delete(a, stage, .{})) |_| return error.ExpectedMissing else |err| if (err != error.ConditionFailed) return err;
                if (stages.update(a, stage, .{ .note = "new" }, .{})) |_| return error.ExpectedMissing else |err| if (err != error.ConditionFailed) return err;
                if (try stages.get(a, stage, .{ .consistent = true }) != null) return error.ItemStillPresent;
                std.debug.print("PASS DynamoDB conflict preservation\n", .{});
            }
            try @field(catalog, "credentials-cache").run(&client, a);
            const msk = aws.kafka;
            const kafka_versions = try msk.listKafkaVersions(&client, a, .{});
            if (kafka_versions.kafkaVersions.len == 0) return error.ExpectedKafkaVersions;
            const broker_configs = try msk.listConfigurations(&client, a, .{});
            if (broker_configs.configurations.len != 1) return error.ExpectedKafkaConfiguration;
            const broker_config = try msk.describeConfiguration(&client, a, broker_configs.configurations[0].arn);
            if (broker_config.latestRevision.revision != 1 or broker_config.kafkaVersions.len != 1 or !eq(u8, broker_config.kafkaVersions[0], "3.6.0")) return error.BadKafkaConfiguration;
            const revisions = try msk.listConfigurationRevisions(&client, a, broker_config.arn, .{});
            if (revisions.revisions.len != 1 or revisions.revisions[0].revision != 1) return error.ExpectedBrokerRevision;
            const props = try msk.describeConfigurationRevision(&client, a, broker_config.arn, revisions.revisions[0].revision);
            if (!eq(u8, props.serverProperties, "YXV0by5jcmVhdGUudG9waWNzLmVuYWJsZT1mYWxzZQ==")) return error.WrongBrokerProperties;
            try @field(catalog, "kafka-list-configuration-revisions").run(&client, a);
            try @field(catalog, "kafka-describe-configuration-revision").run(&client, a);
            try @field(catalog, "kafka-describe-configuration").run(&client, a);
            std.debug.print("PASS MSK configuration inventory\n", .{});
            const rest = aws.apigateway;
            const inventory = try rest.getRestApis(&client, a, .{});
            if (inventory.items.len != 1) return error.ExpectedRestApi;
            const api_info = try rest.getRestApi(&client, a, inventory.items[0].id);
            if (!eq(u8, api_info.name, "zig-rest")) return error.BadRestApi;
            const paths = try rest.getResources(&client, a, api_info.id, .{});
            for (paths.items) |resource| {
                if (eq(u8, resource.path, "/orders")) break;
            } else return error.MissingOrdersPath;
            try @field(catalog, "apigateway-get-resources").run(&client, a);
            std.debug.print("PASS API Gateway REST paths\n", .{});
            const gw = aws.apigatewayv2;
            const apis = try gw.getApis(&client, a, .{});
            if (apis.items.len != 1) return error.ExpectedApi;
            const detail = try gw.getApi(&client, a, apis.items[0].apiId);
            if (!eq(u8, detail.name, "zig-demo") or !eq(u8, detail.protocolType, "HTTP")) return error.WrongApi;
            const routes = try gw.getRoutes(&client, a, detail.apiId, .{});
            const stages = try gw.getStages(&client, a, detail.apiId, .{});
            if (routes.items.len != 1 or !eq(u8, routes.items[0].routeKey, "GET /jobs")) return error.WrongRoute;
            if (stages.items.len != 1 or !eq(u8, stages.items[0].stageName, "demo")) return error.WrongStage;
            const integrations = try gw.getIntegrations(&client, a, detail.apiId, .{});
            if (integrations.items.len != 1) return error.ExpectedIntegration;
            const backend = try gw.getIntegration(&client, a, detail.apiId, integrations.items[0].integrationId);
            const target_path = try std.fmt.allocPrint(a, "integrations/{s}", .{backend.integrationId});
            if (!eq(u8, routes.items[0].target orelse "", target_path) or !eq(u8, backend.integrationType, "HTTP_PROXY") or !eq(u8, backend.integrationMethod orelse "", "GET")) return error.BadIntegration;
            try @field(catalog, "apigatewayv2-get-integration").run(&client, a);
            std.debug.print("PASS API Gateway route integrations\n", .{});
            try @field(catalog, "apigatewayv2-get-apis").run(&client, a);
            std.debug.print("PASS API Gateway v2 API, routes and stages\n", .{});
        }
        {
            const search = aws.opensearch;
            const domains = try search.listDomainNames(&client, a);
            if (domains.len != 1) return error.ExpectedDomain;
            const detail = try search.describeDomain(&client, a, domains[0].DomainName);
            if (!eq(u8, detail.DomainName, "zig-demo") or !eq(u8, detail.EngineVersion orelse "", "OpenSearch_2.11") or detail.ClusterConfig.InstanceCount != 1) return error.WrongDomain;
            const versions = try search.listVersions(&client, a, .{ .maxResults = 5 });
            if (versions.Versions.len == 0) return error.ExpectedVersions;
            if (versions.NextToken) |next| _ = try search.listVersions(&client, a, .{ .maxResults = 5, .nextToken = next });
            try @field(catalog, "opensearch-list-domain-names").run(&client, a);
            std.debug.print("PASS OpenSearch domains and versions\n", .{});
        }
        {
            const db = aws.dynamodb;
            const accepted = try db.updateTimeToLive(&client, a, "Example", .{ .Enabled = true, .AttributeName = "expiresAt" });
            const ttl = try db.describeTimeToLive(&client, a, "Example");
            if (!accepted.Enabled or !eq(u8, ttl.AttributeName orelse "", "expiresAt") or !(eq(u8, ttl.TimeToLiveStatus, "ENABLING") or eq(u8, ttl.TimeToLiveStatus, "ENABLED"))) return error.ExpectedTtl;
            const backups = try db.describeContinuousBackups(&client, a, "Example");
            if (backups.PointInTimeRecoveryDescription == null) return error.ExpectedRecoveryStatus;
            try @field(catalog, "dynamodb-describe-continuous-backups").run(&client, a);
            std.debug.print("PASS DynamoDB TTL and backup report\n", .{});
        }
        {
            const video = aws.kinesisvideo;
            const cameras = try video.listStreams(&client, a, .{});
            if (cameras.StreamInfoList.len != 1) return error.ExpectedVideoStream;
            const camera = try video.describeStream(&client, a, cameras.StreamInfoList[0].StreamName);
            if (camera.DataRetentionInHours != 24 or !eq(u8, camera.StreamName, "zig-demo")) return error.WrongCamera;
            const media_url = try video.getDataEndpoint(&client, a, camera.StreamName, .GET_MEDIA);
            if (media_url.len == 0) return error.MissingMediaEndpoint;
            try @field(catalog, "kinesisvideo-tag-stream").run(&client, a);
            const camera_tags = try video.listTagsForStream(&client, a, camera.StreamName, null);
            if (!eq(u8, camera_tags.Tags.map.get("owner") orelse "", "media")) return error.BadCameraOwner;
            try @field(catalog, "kinesisvideo-untag-stream").run(&client, a);
            if ((try video.listTagsForStream(&client, a, camera.StreamName, null)).Tags.map.contains("owner")) return error.CameraOwnerRemains;
            try @field(catalog, "kinesisvideo-list-tags-for-stream").run(&client, a);
            std.debug.print("PASS Kinesis Video tags\n", .{});
            try @field(catalog, "kinesisvideo-list-streams").run(&client, a);
            std.debug.print("PASS Kinesis Video retention and endpoint\n", .{});
        }
        {
            const backup = aws.backup;
            const vaults = try backup.listBackupVaults(&client, a, .{});
            if (vaults.BackupVaultList.len != 1) return error.ExpectedVault;
            const vault = try backup.describeBackupVault(&client, a, vaults.BackupVaultList[0].BackupVaultName);
            if (!eq(u8, vault.BackupVaultName, "zig-demo") or vault.EncryptionKeyArn == null) return error.WrongVault;
            const points = try backup.listRecoveryPointsByBackupVault(&client, a, vault.BackupVaultName, .{});
            if (points.RecoveryPoints.len != 0) return error.UnexpectedRecoveryPoint;
            try @field(catalog, "backup-list-backup-vaults").run(&client, a);
            std.debug.print("PASS AWS Backup vault inventory and empty recovery list\n", .{});
        }
        {
            const efs = aws.efs;
            const systems = try efs.describeFileSystems(&client, a, null);
            if (systems.FileSystems.len != 1) return error.ExpectedEfs;
            const efs_id = systems.FileSystems[0].FileSystemId;
            const targets = try efs.describeMountTargets(&client, a, efs_id, null);
            const access = try efs.describeAccessPoints(&client, a, efs_id, null);
            if (targets.MountTargets.len != 0 or access.AccessPoints.len != 1) return error.WrongEfsConfiguration;
            try @field(catalog, "efs-describe-file-systems").run(&client, a);
            std.debug.print("PASS EFS inventory and access point\n", .{});
        }
        {
            const scheduler = aws.scheduler;
            const group = try scheduler.getScheduleGroup(&client, a, "zig-demo");
            const jobs = try scheduler.listSchedules(&client, a, group.Name, null);
            if (jobs.Schedules.len != 1 or !eq(u8, jobs.Schedules[0].State, "DISABLED") or !eq(u8, jobs.Schedules[0].GroupName, group.Name)) return error.WrongSchedule;
            const daily = try scheduler.getSchedule(&client, a, group.Name, jobs.Schedules[0].Name);
            if (!eq(u8, daily.ScheduleExpression, "rate(1 day)") or !eq(u8, daily.FlexibleTimeWindow.Mode, "OFF") or !std.mem.endsWith(u8, daily.Target.Arn, ":zig-subscriptions")) return error.BadScheduleDetails;
            try @field(catalog, "scheduler-get-schedule").run(&client, a);
            std.debug.print("PASS Scheduler detail\n", .{});
            try @field(catalog, "scheduler-list-schedule-groups").run(&client, a);
            std.debug.print("PASS Scheduler disabled schedule\n", .{});
        }
        {
            const schemas = aws.schemas;
            const registry = try schemas.describeRegistry(&client, a, "zig-demo");
            const definitions = try schemas.listSchemas(&client, a, registry.RegistryName, null);
            if (definitions.Schemas.len != 1 or !eq(u8, definitions.Schemas[0].SchemaName, "Order") or definitions.Schemas[0].VersionCount != 1) return error.WrongSchema;
            const revisions = try schemas.listSchemaVersions(&client, a, registry.RegistryName, "Order", null);
            if (revisions.SchemaVersions.len != 1) return error.MissingRevision;
            const definition = try schemas.describeSchema(&client, a, registry.RegistryName, "Order", revisions.SchemaVersions[0].SchemaVersion);
            if (!eq(u8, definition.Type, "JSONSchemaDraft4") or !eq(u8, definition.SchemaVersion, "1") or definition.Content.len == 0) return error.BadDefinition;
            try @field(catalog, "schemas-describe-schema").run(&client, a);
            std.debug.print("PASS EventBridge version details\n", .{});
            try @field(catalog, "schemas-list-registries").run(&client, a);
            std.debug.print("PASS EventBridge registry and schema versions\n", .{});
        }
        {
            const devices = try aws.iot.listThings(&client, a, null);
            if (devices.things.len != 1) return error.MissingDevice;
            const device = try aws.iot.describeThing(&client, a, devices.things[0].thingName);
            const principals = try aws.iot.listThingPrincipals(&client, a, device.thingName, null);
            if (!eq(u8, device.thingName, "zig-demo") or device.version != 1 or principals.principals.len != 0) return error.WrongDevice;
            try @field(catalog, "iot-list-things").run(&client, a);
            std.debug.print("PASS IoT device and empty principal list\n", .{});
        }
        {
            const secrets = aws.secretsmanager;
            const metadata = try secrets.describeSecret(&client, a, "app/database");
            const versions = try secrets.listSecretVersionIds(&client, a, metadata.ARN, .{});
            if (versions.Versions.len != 1 or versions.Versions[0].VersionStages.len != 1 or !eq(u8, versions.Versions[0].VersionStages[0], "AWSCURRENT")) return error.ExpectedCurrentVersion;
            try @field(catalog, "secretsmanager-tag-resource").run(&client, a);
            const tagged_secret = try secrets.describeSecret(&client, a, metadata.ARN);
            if (tagged_secret.Tags.len != 1 or !eq(u8, tagged_secret.Tags[0].Value, "platform")) return error.MissingSecretOwner;
            try @field(catalog, "secretsmanager-untag-resource").run(&client, a);
            if ((try secrets.describeSecret(&client, a, metadata.ARN)).Tags.len != 0) return error.SecretOwnerRemains;
            try @field(catalog, "secretsmanager-describe-secret").run(&client, a);
            try @field(catalog, "secretsmanager-list-secrets").run(&client, a);
            std.debug.print("PASS Secrets Manager rotation and version stages\n", .{});
        }
        {
            const inventory = try aws.ssm.describeParameters(&client, a, .{});
            for (inventory.Parameters) |parameter| {
                if (!eq(u8, parameter.Name, "/app/region")) continue;
                const tags = try aws.ssm.listParameterTags(&client, a, parameter.Name);
                if (tags.len != 1 or !eq(u8, tags[0].Key, "team") or !eq(u8, tags[0].Value, "demo")) return error.WrongParameterTags;
                break;
            } else return error.MissingRegionParameter;
            try @field(catalog, "ssm-describe-parameters").run(&client, a);
            std.debug.print("PASS SSM parameter metadata and tags\n", .{});
        }
        {
            const xray = aws.xray;
            const trace_group = try xray.getGroup(&client, a, "zig-demo");
            if (!eq(u8, trace_group.FilterExpression orelse "", "responsetime > 1")) return error.WrongTraceFilter;
            const sampling = try xray.getSamplingRules(&client, a, null);
            if (sampling.SamplingRuleRecords.len == 0) return error.MissingSamplingRule;
            try @field(catalog, "xray-get-groups").run(&client, a);
            try @field(catalog, "xray-get-sampling-rules").run(&client, a);
            std.debug.print("PASS X-Ray group settings and sampling rules\n", .{});
        }
        {
            const rg = aws.resourcegroups;
            const inventory_groups = try rg.listGroups(&client, a, .{});
            if (inventory_groups.GroupIdentifiers.len != 1) return error.ExpectedResourceGroup;
            const resource_group = try rg.getGroup(&client, a, inventory_groups.GroupIdentifiers[0].GroupName);
            if (!eq(u8, resource_group.Name, "zig-demo")) return error.WrongResourceGroup;
            try @field(catalog, "resourcegroups-list-groups").run(&client, a);
            std.debug.print("PASS Resource Groups inventory\n", .{});
        }
        {
            const cw = aws.cloudwatch;
            try @field(catalog, "cloudwatch-put-dashboard").run(&client, a);
            const dashboards = try cw.listDashboards(&client, a, "zig-demo", null);
            if (dashboards.DashboardEntries.len != 1) return error.ExpectedDashboard;
            const board = try cw.getDashboard(&client, a, dashboards.DashboardEntries[0].DashboardName);
            if (std.mem.indexOf(u8, board.DashboardBody, "Job monitor") == null) return error.WrongDashboard;
            try @field(catalog, "cloudwatch-list-dashboards").run(&client, a);
            try @field(catalog, "cloudwatch-delete-dashboards").run(&client, a);
            if ((try cw.listDashboards(&client, a, "zig-demo", null)).DashboardEntries.len != 0) return error.DashboardStillExists;
            std.debug.print("PASS CloudWatch dashboard lifecycle\n", .{});
        }
        {
            const db = aws.dynamodb;
            const snapshot = try db.createBackup(&client, a, "Example", "zig-snapshot");
            const snapshots = try db.listBackups(&client, a, .{ .TableName = "Example" });
            if (snapshots.BackupSummaries.len != 1 or !eq(u8, snapshots.BackupSummaries[0].BackupArn, snapshot.BackupArn)) return error.WrongSnapshot;
            const snapshot_info = try db.describeBackup(&client, a, snapshot.BackupArn);
            if (!eq(u8, snapshot_info.BackupName, "zig-snapshot")) return error.WrongSnapshotName;
            try @field(catalog, "dynamodb-list-backups").run(&client, a);
            std.debug.print("PASS DynamoDB on-demand backup report\n", .{});
        }
        {
            const eks = aws.eks;
            const eks_clusters = try eks.listClusters(&client, a, null);
            if (eks_clusters.clusters.len != 1) return error.ExpectedEksCluster;
            const eks_info = try eks.describeCluster(&client, a, eks_clusters.clusters[0]);
            if (!eq(u8, eks_info.name, "zig-demo") or eks_info.version == null) return error.WrongEksCluster;
            if ((try eks.listNodegroups(&client, a, eks_info.name, null)).nodegroups.len != 0) return error.UnexpectedNodegroup;
            try @field(catalog, "eks-list-clusters").run(&client, a);
            std.debug.print("PASS EKS cluster version and managed node groups\n", .{});
        }
        {
            const networks = try aws.ec2.describeVpcs(&client, a, .{});
            if (networks.vpcs.len == 0) return error.ExpectedVpc;
            const subnets = try aws.ec2.describeSubnets(&client, a, networks.vpcs[0].id, .{});
            if (subnets.subnets.len == 0) return error.ExpectedSubnet;
            for (subnets.subnets) |subnet| if (!eq(u8, subnet.vpc_id, networks.vpcs[0].id)) return error.WrongVpc;
            const security = try aws.ec2.describeSecurityGroups(&client, a, networks.vpcs[0].id, .{});
            if (security.groups.len == 0) return error.ExpectedSecurityGroup;
            for (security.groups) |group| if (!eq(u8, group.vpc_id, networks.vpcs[0].id) or group.id.len == 0 or group.name.len == 0) return error.BadSecurityGroup;
            try @field(catalog, "ec2-describe-security-groups").run(&client, a);
            std.debug.print("PASS EC2 security groups\n", .{});
            const zones = try aws.ec2.describeAvailabilityZones(&client, a);
            if (zones.len == 0 or !eq(u8, zones[0].region, client.region) or zones[0].id.len == 0) return error.InvalidZones;
            try @field(catalog, "ec2-describe-regions").run(&client, a);
            try @field(catalog, "ec2-describe-availability-zones").run(&client, a);
            const gateways = try aws.ec2.describeInternetGateways(&client, a, .{});
            const routing = try aws.ec2.describeRouteTables(&client, a, .{});
            var matched_default = false;
            for (routing.tables) |table| for (table.routes) |route| {
                if (!eq(u8, route.ipv4 orelse "", "0.0.0.0/0")) continue;
                for (gateways.gateways) |gw| {
                    if (!eq(u8, gw.id, route.gateway_id orelse "")) continue;
                    for (gw.attachments) |link| {
                        if (eq(u8, link.vpc_id, table.vpc_id)) matched_default = true;
                    }
                }
            };
            if (!matched_default) return error.MissingDefaultGateway;
            try @field(catalog, "ec2-describe-internet-gateways").run(&client, a);
            try @field(catalog, "ec2-describe-route-tables").run(&client, a);
            try @field(catalog, "ec2-describe-vpcs").run(&client, a);
            std.debug.print("PASS EC2 VPC and subnet capacity\n", .{});
        }
        {
            const db_groups = try aws.rds.describeDBParameterGroups(&client, a, .{ .name = "zig-demo" });
            if (db_groups.items.len != 1) return error.ExpectedDbGroup;
            const overrides = try aws.rds.describeDBParameters(&client, a, .{ .group = db_groups.items[0].name, .source = .user });
            if (overrides.items.len != 1 or !eq(u8, overrides.items[0].name, "log_statement") or !eq(u8, overrides.items[0].value orelse "", "all")) return error.WrongOverride;
            const releases = try aws.rds.describeDBEngineVersions(&client, a, .{ .engine = "postgres", .max_records = 20 });
            if (releases.items.len == 0 or !eq(u8, releases.items[0].engine, "postgres") or !std.mem.startsWith(u8, releases.items[0].family, "postgres")) return error.BadEngineFamily;
            if (releases.marker) |next| {
                const more = try aws.rds.describeDBEngineVersions(&client, a, .{ .engine = "postgres", .marker = next, .max_records = 20 });
                if (more.items.len == 0 or eq(u8, more.items[0].version, releases.items[0].version)) return error.BadEnginePage;
            }
            try @field(catalog, "rds-describe-db-engine-versions").run(&client, a);
            try @field(catalog, "rds-describe-db-parameter-groups").run(&client, a);
            std.debug.print("PASS RDS user parameter overrides\n", .{});
        }
        {
            const batch_queues = try aws.batch.describeJobQueues(&client, a, .{});
            const compute = try aws.batch.describeComputeEnvironments(&client, a, .{});
            const jobs = try aws.batch.describeJobDefinitions(&client, a, .{});
            if (batch_queues.jobQueues.len != 1 or compute.computeEnvironments.len != 1 or jobs.jobDefinitions.len != 1 or jobs.jobDefinitions[0].revision != 1) return error.WrongBatchInventory;
            const order = batch_queues.jobQueues[0].computeEnvironmentOrder;
            if (order.len != 1 or !eq(u8, order[0].computeEnvironment, compute.computeEnvironments[0].computeEnvironmentArn)) return error.WrongBatchEnvironment;
            try @field(catalog, "batch-describe-job-queues").run(&client, a);
            std.debug.print("PASS AWS Batch queue and compute environment\n", .{});
        }
        {
            const ac = aws.appconfig;
            const apps = try ac.listApplications(&client, a, null);
            if (apps.Items.len != 1) return error.ExpectedAppConfig;
            const envs = try ac.listEnvironments(&client, a, apps.Items[0].Id, null);
            const profiles = try ac.listConfigurationProfiles(&client, a, apps.Items[0].Id, null);
            if (envs.Items.len != 1 or profiles.Items.len != 1 or !eq(u8, envs.Items[0].Name, "staging") or !eq(u8, profiles.Items[0].Name, "settings")) return error.WrongAppConfig;
            try @field(catalog, "appconfig-list-applications").run(&client, a);
            std.debug.print("PASS AppConfig environments and profiles\n", .{});
        }
        {
            const asg = aws.autoscaling;
            const groups = try asg.describeAutoScalingGroups(&client, a, null);
            // Elastic Beanstalk adds a group of its own.
            const group = for (groups.items) |g| {
                if (eq(u8, g.name, "zig-demo")) break g;
            } else return error.MissingScalingGroup;
            if (group.desired != 0 or group.max_size != 2) return error.WrongScalingGroup;
            const policies = try asg.describePolicies(&client, a, group.name, null);
            if (policies.items.len != 1 or !eq(u8, policies.items[0].name, "grow")) return error.WrongScalingPolicy;
            const scheduled = try asg.describeScheduledActions(&client, a, group.name, null);
            if (scheduled.items.len != 1 or scheduled.items[0].desired != 1 or !eq(u8, scheduled.items[0].recurrence orelse "", "0 9 * * 1-5")) return error.BadScalingSchedule;
            try @field(catalog, "autoscaling-describe-scheduled-actions").run(&client, a);
            std.debug.print("PASS Auto Scaling scheduled actions\n", .{});
            try @field(catalog, "autoscaling-describe-auto-scaling-groups").run(&client, a);
            std.debug.print("PASS EC2 Auto Scaling capacity and policies\n", .{});
        }
        {
            const elb = aws.elbv2;
            const balancers = try elb.describeLoadBalancers(&client, a, null);
            if (balancers.items.len != 1) return error.ExpectedLoadBalancer;
            const listeners = try elb.describeListeners(&client, a, balancers.items[0].arn, null);
            const targets = try elb.describeTargetGroups(&client, a, balancers.items[0].arn, null);
            if (listeners.items.len != 1 or listeners.items[0].port != 80 or targets.items.len != 1 or !eq(u8, targets.items[0].name, "zig-demo")) return error.WrongBalancer;
            const health = try elb.describeTargetHealth(&client, a, targets.items[0].arn);
            if (health.len != 1 or health[0].port != 8080 or health[0].state.len == 0 or health[0].id.len == 0) return error.BadTargetHealth;
            try @field(catalog, "elbv2-describe-target-health").run(&client, a);
            std.debug.print("PASS ELB target health\n", .{});
            try @field(catalog, "elbv2-describe-load-balancers").run(&client, a);
            std.debug.print("PASS ELB listener and target group\n", .{});
        }
        const cognito = aws.cognito;
        const pool = try cognito.createUserPool(&client, a, "zig-demo");
        const detail = try cognito.describeUserPool(&client, a, pool.Id);
        if (!eq(u8, detail.Name, "zig-demo") or !eq(u8, detail.Id, pool.Id)) return error.WrongPool;
        const pools = try cognito.listUserPools(&client, a, .{});
        var found_pool = false;
        for (pools.UserPools) |item| {
            if (eq(u8, item.Id, pool.Id)) found_pool = true;
        }
        if (!found_pool) return error.MissingPool;
        {
            const pool_id = init.environ_map.get("TEST_APP_POOL") orelse return error.MissingAppPool;
            const apps = try cognito.listUserPoolClients(&client, a, pool_id, .{});
            if (apps.UserPoolClients.len != 1) return error.MissingPoolClient;
            const settings = try cognito.describeUserPoolClient(&client, a, pool_id, apps.UserPoolClients[0].ClientId);
            if (!eq(u8, settings.ClientName, "zig-web") or settings.EnableTokenRevocation != true) return error.WrongPoolClient;
            try @field(catalog, "cognito-list-user-pool-clients").run(&client, a);
            std.debug.print("PASS Cognito app client settings\n", .{});
        }
        try cognito.deleteUserPool(&client, a, pool.Id);
        std.debug.print("PASS Cognito user pool lifecycle\n", .{});
        const cb = aws.codebuild;
        try @field(catalog, "codebuild-create-project").run(&client, a);
        const projects = try cb.listProjects(&client, a, null);
        var found_project = false;
        for (projects.projects) |name| {
            if (eq(u8, name, "zig-demo")) found_project = true;
        }
        if (!found_project) return error.MissingProject;
        const builds = try cb.batchGetProjects(&client, a, &.{"zig-demo"});
        if (builds.projects.len != 1 or !eq(u8, builds.projects[0].name, "zig-demo")) return error.WrongProject;
        {
            const started_build = try cb.startBuild(&client, a, "zig-demo");
            const build_ids = try cb.listBuildsForProject(&client, a, started_build.projectName, null);
            if (build_ids.ids.len != 1 or !eq(u8, build_ids.ids[0], started_build.id)) return error.WrongBuildId;
            const batch = try cb.batchGetBuilds(&client, a, &.{ started_build.id, "zig-demo:12345678-1234-1234-1234-123456789012" });
            if (batch.builds.len != 1 or batch.buildsNotFound.len != 1 or !eq(u8, batch.builds[0].id, started_build.id)) return error.WrongBuildBatch;
            const regional = try cb.listBuilds(&client, a, .{});
            if (regional.ids.len != 1 or !eq(u8, regional.ids[0], started_build.id)) return error.BadRegionalBuilds;
            try @field(catalog, "codebuild-list-builds").run(&client, a);
            std.debug.print("PASS CodeBuild regional builds\n", .{});
            try @field(catalog, "codebuild-list-builds-for-project").run(&client, a);
            std.debug.print("PASS CodeBuild results and missing ID\n", .{});
        }
        try cb.deleteProject(&client, a, "zig-demo");
        std.debug.print("PASS CodeBuild project lifecycle\n", .{});
        const ecr = aws.ecr;
        const repo = try ecr.createRepository(&client, a, "zig-demo");
        const repos = try ecr.describeRepositories(&client, a, .{ .repositoryNames = &.{repo.repositoryName} });
        if (repos.repositories.len != 1 or !eq(u8, repo.repositoryArn, repos.repositories[0].repositoryArn)) return error.BadRepository;
        const images = try ecr.listImages(&client, a, .{ .repositoryName = repo.repositoryName });
        if (images.imageIds.len != 0) return error.UnexpectedImage;
        {
            const details = try ecr.describeImages(&client, a, .{ .repositoryName = "zig-image" });
            if (details.imageDetails.len != 1 or details.imageDetails[0].imageTags.len != 1 or !eq(u8, details.imageDetails[0].imageTags[0], "demo")) return error.WrongImageTag;
            const scanning = try ecr.getRegistryScanningConfiguration(&client, a);
            if (!eq(u8, scanning.scanType, "BASIC")) return error.WrongScanningType;
            try @field(catalog, "ecr-get-registry-scanning-configuration").run(&client, a);
            std.debug.print("PASS ECR tag and registry scanning report\n", .{});
        }
        {
            try @field(catalog, "ecr-tag-resource").run(&client, a);
            const tagged = try ecr.listTagsForResource(&client, a, repo.repositoryArn);
            if (tagged.len != 1 or !eq(u8, tagged[0].Key, "owner") or !eq(u8, tagged[0].Value, "analytics")) return error.WrongOwner;
            try @field(catalog, "ecr-list-tags-for-resource").run(&client, a);
            try @field(catalog, "ecr-untag-resource").run(&client, a);
            if ((try ecr.listTagsForResource(&client, a, repo.repositoryArn)).len != 0) return error.OwnerRemains;
            std.debug.print("PASS ECR tags\n", .{});
        }
        const deleted_repo = try ecr.deleteRepository(&client, a, repo.repositoryName);
        if (!eq(u8, repo.repositoryArn, deleted_repo.repositoryArn)) return error.WrongRepository;
        std.debug.print("PASS ECR repository lifecycle and image list\n", .{});
        const sf = aws.stepfunctions;
        const machine = try sf.createStateMachine(&client, a, "zig-demo", "arn:aws:iam::123456789012:role/demo", "{\"StartAt\":\"Done\",\"States\":{\"Done\":{\"Type\":\"Succeed\"}}}");
        const described = try sf.describeStateMachine(&client, a, machine.stateMachineArn);
        if (!eq(u8, described.name, "zig-demo")) return error.BadStateMachine;
        const execution = try sf.startExecution(&client, a, machine.stateMachineArn, "{}");
        const details = try sf.describeExecution(&client, a, execution.executionArn);
        if (!eq(u8, details.stateMachineArn, machine.stateMachineArn) or !(eq(u8, details.status, "RUNNING") or eq(u8, details.status, "SUCCEEDED"))) return error.BadExecution;
        {
            const machines = try sf.listStateMachines(&client, a, .{});
            if (machines.stateMachines.len != 1 or !eq(u8, machines.stateMachines[0].type, "STANDARD")) return error.ExpectedStandardWorkflow;
            const runs = try sf.listExecutions(&client, a, machines.stateMachines[0].stateMachineArn, .{});
            if (runs.executions.len != 1 or !eq(u8, runs.executions[0].executionArn, execution.executionArn)) return error.WrongWorkflowRun;
            const history = try sf.getExecutionHistory(&client, a, execution.executionArn, .{});
            if (history.events.len == 0 or !eq(u8, history.events[0].type, "ExecutionStarted")) return error.ExpectedExecutionStart;
            try @field(catalog, "stepfunctions-get-execution-history").run(&client, a);
            std.debug.print("PASS Step Functions history\n", .{});
            try @field(catalog, "stepfunctions-list-state-machines").run(&client, a);
            std.debug.print("PASS Step Functions execution inventory\n", .{});
        }
        try sf.deleteStateMachine(&client, a, machine.stateMachineArn);
        std.debug.print("PASS Step Functions lifecycle\n", .{});
        const k = aws.kinesis;
        try k.createStream(&client, a, "zig-demo", 1);
        const stream_info = try k.describeStream(&client, a, "zig-demo");
        if (stream_info.Shards.len != 1) return error.MissingShard;
        const written = try k.putRecord(&client, a, "zig-demo", "key", "hello");
        if (!eq(u8, written.ShardId, stream_info.Shards[0].ShardId)) return error.WrongShard;
        const cursor = try k.getShardIterator(&client, a, "zig-demo", written.ShardId);
        const records = try k.getRecords(&client, a, cursor, 10);
        if (records.Records.len != 1 or !eq(u8, records.Records[0].Data, "hello") or !eq(u8, records.Records[0].SequenceNumber, written.SequenceNumber)) return error.BadRecord;
        {
            const inventory = try k.listStreams(&client, a, null, 100);
            if (inventory.StreamNames.len != 1) return error.ExpectedStream;
            const metadata = try k.describeStreamSummary(&client, a, inventory.StreamNames[0]);
            if (metadata.OpenShardCount != 1 or metadata.RetentionPeriodHours == 0) return error.BadStreamSummary;
            const shards = try k.listShards(&client, a, .{ .stream = metadata.StreamName });
            if (shards.Shards.len != 1 or !eq(u8, shards.Shards[0].ShardId, written.ShardId)) return error.UnexpectedShard;
            try @field(catalog, "kinesis-list-streams").run(&client, a);
            std.debug.print("PASS Kinesis inventory and retention\n", .{});
        }
        {
            try @field(catalog, "kinesis-add-tags-to-stream").run(&client, a);
            const tagged = try k.listTagsForStream(&client, a, "zig-demo", null, 50);
            if (tagged.Tags.len != 1 or !eq(u8, tagged.Tags[0].Key, "demo-owner") or !eq(u8, tagged.Tags[0].Value orelse "", "analytics")) return error.BadStreamTag;
            try @field(catalog, "kinesis-list-tags-for-stream").run(&client, a);
            try @field(catalog, "kinesis-remove-tags-from-stream").run(&client, a);
            if ((try k.listTagsForStream(&client, a, "zig-demo", null, 50)).Tags.len != 0) return error.StreamTagRemains;
            std.debug.print("PASS Kinesis tags\n", .{});
        }
        {
            try @field(catalog, "kinesis-put-records").run(&client, a);
            const start = try k.getShardIterator(&client, a, "zig-demo", written.ShardId);
            const all = try k.getRecords(&client, a, start, 10);
            var matches: usize = 0;
            for (all.Records) |item| {
                if (eq(u8, item.PartitionKey, "sensor-a") and eq(u8, item.Data, "{\"tempC\":22}")) matches |= 1;
                if (eq(u8, item.PartitionKey, "sensor-b") and eq(u8, item.Data, "{\"tempC\":19}")) matches |= 2;
            }
            if (matches != 3) return error.MissingSensorReadings;
            std.debug.print("PASS Kinesis batch readings\n", .{});
        }
        {
            const stream_meta = try k.describeStreamSummary(&client, a, "zig-demo");
            for (0..40) |_| {
                if (eq(u8, (try k.describeStreamSummary(&client, a, "zig-demo")).StreamStatus, "ACTIVE")) break;
                try init.io.sleep(.fromMilliseconds(250), .awake);
            } else return error.StreamNotReady;
            try @field(catalog, "kinesis-register-stream-consumer").run(&client, a);
            const consumers = try k.listStreamConsumers(&client, a, .{ .StreamARN = stream_meta.StreamARN });
            if (consumers.Consumers.len != 1 or !eq(u8, consumers.Consumers[0].ConsumerName, "zig-worker")) return error.BadConsumer;
            for (0..40) |_| {
                const worker = try k.describeStreamConsumer(&client, a, consumers.Consumers[0].ConsumerARN);
                if (eq(u8, worker.ConsumerStatus, "ACTIVE")) break;
                try init.io.sleep(.fromMilliseconds(250), .awake);
            } else return error.ConsumerNotReady;
            try @field(catalog, "kinesis-describe-stream-consumer").run(&client, a);
            try @field(catalog, "kinesis-deregister-stream-consumer").run(&client, a);
            for (0..40) |_| {
                if ((try k.listStreamConsumers(&client, a, .{ .StreamARN = stream_meta.StreamARN })).Consumers.len == 0) break;
                try init.io.sleep(.fromMilliseconds(250), .awake);
            } else return error.ConsumerStillPresent;
            std.debug.print("PASS Kinesis consumers\n", .{});
        }
        try k.deleteStream(&client, a, "zig-demo");
        std.debug.print("PASS Kinesis stream round trip\n", .{});
        const logs = aws.cloudwatchlogs;
        {
            const filters = try logs.describeMetricFilters(&client, a, .{ .logGroupName = "filter-report" });
            if (filters.metricFilters.len != 1) return error.ExpectedMetricFilter;
            const matches = try logs.testMetricFilter(&client, a, filters.metricFilters[0].filterPattern, &.{ "ERROR sample", "INFO other" });
            if (matches.len != 1 or !eq(u8, matches[0].eventMessage, "ERROR sample")) return error.WrongFilterMatch;
            if ((try logs.describeSubscriptionFilters(&client, a, .{ .logGroupName = "filter-report" })).subscriptionFilters.len != 0) return error.UnexpectedSubscription;
            try @field(catalog, "cloudwatchlogs-describe-metric-filters").run(&client, a);
            std.debug.print("PASS CloudWatch Logs filters and sample matching\n", .{});
        }
        try logs.createLogGroup(&client, a, "zig-demo");
        try logs.createLogStream(&client, a, "zig-demo", "jobs");
        const stamp: i64 = @intCast(std.Io.Timestamp.now(client.http.io, .real).toMilliseconds());
        try logs.putLogEvents(&client, a, "zig-demo", "jobs", &.{.{ .timestamp = stamp, .message = "hello" }});
        const page_logs = try logs.getLogEvents(&client, a, .{ .logGroupName = "zig-demo", .logStreamName = "jobs", .startFromHead = true });
        if (page_logs.events.len != 1 or !eq(u8, page_logs.events[0].message, "hello") or page_logs.events[0].timestamp != stamp) return error.MissingLog;
        {
            try logs.createLogStream(&client, a, "zig-demo", "jobs-2");
            try logs.putLogEvents(&client, a, "zig-demo", "jobs-2", &.{.{ .timestamp = stamp, .message = "ERROR timeout" }});
            const found = try logs.filterLogEvents(&client, a, .{ .logGroupName = "zig-demo", .filterPattern = "ERROR" });
            if (found.events.len != 1 or !eq(u8, found.events[0].logStreamName, "jobs-2") or !eq(u8, found.events[0].message, "ERROR timeout")) return error.BadLogSearch;
            try @field(catalog, "cloudwatchlogs-filter-log-events").run(&client, a);
            std.debug.print("PASS CloudWatch Logs event search\n", .{});
            const listed = try logs.describeLogGroups(&client, a, .{ .logGroupNamePrefix = "zig-demo" });
            if (listed.logGroups.len != 1 or !eq(u8, listed.logGroups[0].logGroupName, "zig-demo")) return error.WrongLogGroup;
            const first = try logs.describeLogStreams(&client, a, .{ .logGroupName = listed.logGroups[0].logGroupName, .logStreamNamePrefix = "jobs", .limit = 1 });
            if (first.logStreams.len != 1 or !eq(u8, first.logStreams[0].logStreamName, "jobs")) return error.WrongLogStream;
            const second = try logs.describeLogStreams(&client, a, .{ .logGroupName = "zig-demo", .logStreamNamePrefix = "jobs", .limit = 1, .nextToken = first.nextToken orelse return error.MissingStreamToken });
            if (second.logStreams.len != 1 or !eq(u8, second.logStreams[0].logStreamName, "jobs-2")) return error.WrongStreamPage;
            try @field(catalog, "cloudwatchlogs-describe-log-groups").run(&client, a);
            try @field(catalog, "cloudwatchlogs-delete-log-stream").run(&client, a);
            const remaining = try logs.describeLogStreams(&client, a, .{ .logGroupName = "zig-demo" });
            if (remaining.logStreams.len != 1 or !eq(u8, remaining.logStreams[0].logStreamName, "jobs-2")) return error.BadStreamDeletion;
        }
        {
            try @field(catalog, "cloudwatchlogs-put-retention-policy").run(&client, a);
            const limited = try logs.describeLogGroups(&client, a, .{ .logGroupNamePrefix = "zig-demo" });
            if (limited.logGroups.len != 1 or limited.logGroups[0].retentionInDays != 7) return error.ExpectedWeek;
            try @field(catalog, "cloudwatchlogs-describe-log-groups").run(&client, a);
            try @field(catalog, "cloudwatchlogs-delete-retention-policy").run(&client, a);
            const unlimited = try logs.describeLogGroups(&client, a, .{ .logGroupNamePrefix = "zig-demo" });
            if (unlimited.logGroups.len != 1 or unlimited.logGroups[0].retentionInDays != null) return error.ExpectedNoExpiration;
            std.debug.print("PASS CloudWatch Logs retention policy lifecycle\n", .{});
        }
        try logs.deleteLogGroup(&client, a, "zig-demo");
        std.debug.print("PASS CloudWatch Logs round trip\n", .{});
        const bus = try aws.eventbridge.createEventBus(&client, a, "zig-demo");
        const info = try aws.eventbridge.describeEventBus(&client, a, "zig-demo");
        if (!eq(u8, bus.EventBusArn, info.Arn)) return error.BadBus;
        const sent_events = try aws.eventbridge.putEvents(&client, a, &.{.{ .Source = "zig.demo", .DetailType = "Job", .Detail = "{}", .EventBusName = info.Name }});
        if (sent_events.hasFailures()) return error.EventRejected;
        {
            const events = aws.eventbridge;
            const rule_arn = try events.putRule(&client, a, .{ .Name = "zig-demo-jobs", .EventBusName = info.Name, .EventPattern = "{\"source\":[\"zig.demo\"]}" });
            const rule = try events.describeRule(&client, a, "zig-demo-jobs", info.Name);
            if (!eq(u8, rule.Arn, rule_arn) or !eq(u8, rule.State, "DISABLED")) return error.BadRule;
            const rules = try events.listRules(&client, a, .{ .EventBusName = info.Name, .NamePrefix = "zig-demo-" });
            if (rules.Rules.len != 1 or !eq(u8, rules.Rules[0].Name, rule.Name)) return error.MissingRule;
            const destinations = try events.listTargetsByRule(&client, a, .{ .Rule = "zig-demo-target" });
            if (destinations.Targets.len != 1 or !eq(u8, destinations.Targets[0].Id, "jobs") or !std.mem.endsWith(u8, destinations.Targets[0].Arn, ":zig-subscriptions")) return error.WrongRuleTarget;
            const buses = try events.listEventBuses(&client, a, .{ .NamePrefix = "zig-demo" });
            if (buses.EventBuses.len != 1 or !eq(u8, buses.EventBuses[0].Arn, info.Arn)) return error.MissingBus;
            const reverse = try events.listRuleNamesByTarget(&client, a, .{ .TargetArn = destinations.Targets[0].Arn, .EventBusName = "default" });
            if (reverse.RuleNames.len != 1 or !eq(u8, reverse.RuleNames[0], "zig-demo-target")) return error.BadReverseLookup;
            try @field(catalog, "eventbridge-list-rule-names-by-target").run(&client, a);
            std.debug.print("PASS EventBridge reverse lookup\n", .{});
            try @field(catalog, "eventbridge-list-rules").run(&client, a);
            try events.deleteRule(&client, a, rule.Name, info.Name);
            if ((try events.listRules(&client, a, .{ .EventBusName = info.Name })).Rules.len != 0) return error.RuleStillExists;
            std.debug.print("PASS EventBridge disabled rules and SQS targets\n", .{});
        }
        try aws.eventbridge.deleteEventBus(&client, a, info.Name);
        std.debug.print("PASS EventBridge bus lifecycle and publish\n", .{});
        const first = try aws.lambda.listFunctions(&client, a, .{ .MaxItems = 1 });
        if (first.Functions.len != 1) return error.BadLambdaPage;
        const second = try aws.lambda.listFunctions(&client, a, .{ .Marker = first.NextMarker orelse return error.MissingMarker, .MaxItems = 1 });
        if (second.Functions.len != 1 or eq(u8, first.Functions[0].FunctionArn, second.Functions[0].FunctionArn)) return error.RepeatedFunction;
        const cfg = try aws.lambda.getFunctionConfiguration(&client, a, "zig-demo");
        {
            try aws.lambda.tagResource(&client, a, cfg.FunctionArn, &.{ .{ .key = "team", .value = "demo" }, .{ .key = "env", .value = "test" } });
            const tags = try aws.lambda.listTags(&client, a, cfg.FunctionArn);
            if (!eq(u8, tags.map.get("team") orelse "", "demo")) return error.MissingFunctionTag;
            try @field(catalog, "lambda-list-tags").run(&client, a);
            try aws.lambda.untagResource(&client, a, cfg.FunctionArn, &.{ "team", "env" });
            const remaining = try aws.lambda.listTags(&client, a, cfg.FunctionArn);
            if (remaining.map.contains("team") or remaining.map.contains("env")) return error.UnexpectedFunctionTag;
            std.debug.print("PASS Lambda function tags\n", .{});
        }
        {
            const mappings = try aws.lambda.listEventSourceMappings(&client, a, cfg.FunctionName, .{});
            if (mappings.EventSourceMappings.len != 1) return error.ExpectedSourceMapping;
            const mapping = try aws.lambda.getEventSourceMapping(&client, a, mappings.EventSourceMappings[0].UUID);
            if (mapping.BatchSize != 5 or !std.mem.endsWith(u8, mapping.EventSourceArn orelse "", ":zig-subscriptions") or !eq(u8, mapping.FunctionArn, cfg.FunctionArn)) return error.BadSourceMapping;
            try @field(catalog, "lambda-get-event-source-mapping").run(&client, a);
            std.debug.print("PASS Lambda source mapping\n", .{});
        }
        const by_arn = try aws.lambda.getFunctionConfiguration(&client, a, cfg.FunctionArn);
        if (!eq(u8, by_arn.FunctionName, "zig-demo")) return error.WrongFunction;
        {
            const alias = try aws.lambda.getAlias(&client, a, cfg.FunctionArn, "live");
            const alias_page = try aws.lambda.listAliases(&client, a, "zig-demo", .{ .FunctionVersion = alias.FunctionVersion });
            if (alias_page.Aliases.len != 1 or !eq(u8, alias_page.Aliases[0].AliasArn, alias.AliasArn)) return error.MissingAlias;
            const releases = try aws.lambda.listVersionsByFunction(&client, a, "zig-demo", .{});
            for (releases.Versions) |item| {
                if (eq(u8, item.Version orelse "", alias.FunctionVersion)) break;
            } else return error.MissingAliasVersion;
            try @field(catalog, "lambda-list-aliases").run(&client, a);
            std.debug.print("PASS Lambda published version and alias lookup\n", .{});
            const echo = try aws.lambda.invoke(&client, a, cfg.FunctionArn, "{\"n\": 1}", .{ .Qualifier = "live", .LogType = .Tail });
            if (echo.StatusCode != 200 or echo.FunctionError != null or echo.LogResult == null or !eq(u8, echo.Payload, "{\"n\": 1}") or !eq(u8, echo.ExecutedVersion orelse "", alias.FunctionVersion)) return error.BadInvocation;
            const crash = try aws.lambda.invoke(&client, a, "zig-demo", "\"fail\"", .{});
            if (crash.StatusCode != 200 or !eq(u8, crash.FunctionError orelse "", "Unhandled") or std.mem.indexOf(u8, crash.Payload, "boom") == null) return error.MissingFunctionError;
            const queued = try aws.lambda.invoke(&client, a, "zig-demo", "{}", .{ .InvocationType = .Event });
            const dry = try aws.lambda.invoke(&client, a, "zig-demo", "{}", .{ .InvocationType = .DryRun });
            if (queued.StatusCode != 202 or dry.StatusCode != 204) return error.BadInvocationStatus;
            try @field(catalog, "lambda-invoke").run(&client, a);
            try @field(catalog, "typed-lambda").run(&client, a);
            std.debug.print("PASS Lambda invocation and function error\n", .{});
        }
        std.debug.print("PASS Lambda pagination and configuration by name and ARN\n", .{});
    }
    var failed: usize = 0;
    inline for (cases) |name| {
        if (init.environ_map.get("TEST_MUTANT") == null or eq(u8, name, "ssm-get-parameter")) {
            client.last_error = "";
            if (run(name, &client, init)) |_| {
                std.debug.print("PASS {s}\n", .{name});
            } else |err| {
                if (eq(u8, name, "costexplorer-get-cost-and-usage") and err == error.Aws and eq(u8, client.last_error, "NotImplemented")) {
                    std.debug.print("SKIP {s} NotImplemented by emulator\n", .{name});
                } else {
                    failed += 1;
                    std.debug.print("FAIL {s} {s} {s}\n", .{ name, @errorName(err), client.last_error });
                }
            }
        }
    }
    if (failed != 0) return error.ServiceChecksFailed;
}
