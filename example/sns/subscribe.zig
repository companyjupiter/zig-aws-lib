const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const topic = "arn:aws:sns:us-east-1:123456789012:zig-demo";
    const arn = try connect(client, a, topic, "jobs");
    std.debug.print("Subscription {s}\n", .{arn});
}

pub fn connect(client: *aws.Client, a: std.mem.Allocator, topic: []const u8, queue_name: []const u8) ![]const u8 {
    const url = try aws.sqs.getQueueUrl(client, a, queue_name);
    const attrs = try aws.sqs.getQueueAttributes(client, a, url, &.{"QueueArn"});
    const queue_arn = attrs.map.get("QueueArn") orelse return error.MissingQueueArn;
    return aws.sns.subscribe(client, a, topic, "sqs", queue_arn);
}
