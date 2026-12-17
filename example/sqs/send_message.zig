const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.getQueueUrl(client, a, "jobs");
    const sent = try aws.sqs.sendMessage(client, a, .{ .QueueUrl = url, .MessageBody = "Hello from Zig" });
    std.debug.print("Sent {s}\n", .{sent.MessageId});
}
