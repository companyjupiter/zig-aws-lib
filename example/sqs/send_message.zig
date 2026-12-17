const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const sent = try aws.sqs.sendMessage(client, a, .{ .QueueUrl = "https://sqs.us-east-1.amazonaws.com/123456789012/jobs", .MessageBody = "Hello from Zig" });
    std.debug.print("Sent {s}\n", .{sent.MessageId});
}
