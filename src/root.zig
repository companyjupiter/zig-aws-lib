//! zig-aws-lib. All results use the caller's arena. No ambient credential lookup.
pub const bedrock = @import("services/bedrock/root.zig");
pub const cloudwatch = @import("services/cloudwatch/root.zig");
pub const eventbridge = @import("services/eventbridge/root.zig");
pub const cloudwatchlogs = @import("services/cloudwatchlogs/root.zig");
pub const kinesis = @import("services/kinesis/root.zig");
pub const stepfunctions = @import("services/stepfunctions/root.zig");
pub const ecr = @import("services/ecr/root.zig");
pub const costexplorer = @import("services/costexplorer/root.zig");
pub const dynamodb = @import("services/dynamodb/root.zig");
pub const ec2 = @import("services/ec2/root.zig");
pub const sts = @import("services/sts/root.zig");
pub const Client = @import("core/client.zig").Client;
pub const Credentials = sigv4.Credentials;
pub const Provider = @import("core/client.zig").Provider;
pub const iam = @import("services/iam/root.zig");
pub const lambda = @import("services/lambda/root.zig");
pub const kms = @import("services/kms/root.zig");
pub const secretsmanager = @import("services/secretsmanager/root.zig");
pub const sigv4 = @import("core/sigv4.zig");
pub const s3 = @import("services/s3/root.zig");
pub const sns = @import("services/sns/root.zig");
pub const sqs = @import("services/sqs/root.zig");
pub const ssm = @import("services/ssm/root.zig");
test "region and endpoint checks precede credentials and transport" {
    const std = @import("std");
    _ = sigv4;
    _ = lambda;
    _ = cloudwatch;
    _ = eventbridge;
    _ = cloudwatchlogs;
    _ = kinesis;
    _ = stepfunctions;
    _ = ecr;
    _ = sns;
    _ = sqs;
    _ = ssm;
    _ = iam;
    _ = kms;
    _ = secretsmanager;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectError(error.InvalidRegion, Client.init(std.testing.allocator, std.testing.io, "us-east-1/example1"));
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    const bucket = try s3.Bucket.init(&client, a, "a.b.example");
    try std.testing.expectEqualStrings("s3.us-east-1.amazonaws.com", bucket.host);
    try std.testing.expectEqualStrings("/a.b.example/", bucket.root);
    try std.testing.expectError(error.InvalidBucket, s3.Bucket.init(&client, a, "bad/bucket"));
    try std.testing.expectError(error.InvalidEndpoint, client.request(a, .GetParameter, .{ .host = "ssm.us-east-1.amazonaws.com.example.org" }));
    try std.testing.expectError(error.InvalidTarget, client.request(a, .HeadObject, .{ .host = bucket.host, .path = "/key?unsigned" }));
    try std.testing.expectError(error.MissingCredentials, secretsmanager.getSecretValue(&client, a, "example"));
    try std.testing.expectError(error.InvalidKey, bucket.putBytes(a, "", "hello", .{}));
    try std.testing.expectError(error.InvalidKeyId, bucket.putBytes(a, "key", "", .{ .encryption = .{ .kms = "" } }));
    try std.testing.expectError(error.MissingCredentials, bucket.putBytes(a, "key", "hello", .{ .once = true }));
    try std.testing.expectError(error.MissingCredentials, bucket.getObject(a, "example"));
    try std.testing.expectError(error.MissingCredentials, ssm.getParameter(&client, a, "/example", false));
    try std.testing.expectError(error.MissingCredentials, sts.getCallerIdentity(&client, a));
    try std.testing.expectError(error.InvalidDuration, sts.assumeRole(&client, a, .{ .arn = "", .session_name = "demo", .duration_s = 1 }));
    try std.testing.expectError(error.MissingCredentials, ec2.describeInstances(&client, a, .{}));
    try std.testing.expectError(error.MissingCredentials, dynamodb.listTables(&client, a, .{}));
    try std.testing.expectError(error.MissingCredentials, bedrock.converse(&client, a, "example:0", .{}));
    try std.testing.expectError(error.MissingCredentials, bedrock.invokeModel(&client, a, "example:0", .{}));
    try std.testing.expectError(error.InvalidPeriod, costexplorer.getCostAndUsage(&client, a, .{
        .TimePeriod = .{ .Start = "2026-03-01", .End = "2026-03-01" },
        .Metrics = &.{"UnblendedCost"},
    }));
}
