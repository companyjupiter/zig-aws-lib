const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.getQueueUrl(client, a, "jobs");
    const messages = try aws.sqs.receiveMessage(client, a, .{ .QueueUrl = url, .WaitTimeSeconds = 10, .MaxNumberOfMessages = 5 });
    for (messages) |message| std.debug.print("Received {s}\n", .{message.MessageId});
}
