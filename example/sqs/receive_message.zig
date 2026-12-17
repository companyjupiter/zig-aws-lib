const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const messages = try aws.sqs.receiveMessage(client, a, .{ .QueueUrl = "https://sqs.us-east-1.amazonaws.com/123456789012/jobs", .WaitTimeSeconds = 10, .MaxNumberOfMessages = 5 });
    for (messages) |message| std.debug.print("Received {s}\n", .{message.MessageId});
}
