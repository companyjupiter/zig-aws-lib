const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.getQueueUrl(client, a, "jobs");
    const request: aws.typed.Request(.sqs_send) = .{ .QueueUrl = url, .MessageBody = "Hello from Zig" };
    const sent: aws.typed.Response(.sqs_send) = try aws.typed.call(client, a, .sqs_send, request);
    std.debug.print("Sent {s}\n", .{sent.MessageId});
}
