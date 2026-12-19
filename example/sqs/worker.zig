const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    return runArgs(client, a, &.{ "jobs", "1" });
}

pub const usage = " QUEUE_NAME POLLS";
pub const arg_count = 2;
pub fn handle(_: std.mem.Allocator, message: aws.sqs.Message) !void {
    if (!std.mem.eql(u8, message.Body, "ping")) return error.UnknownJob;
    std.debug.print("pong {s}\n", .{message.MessageId});
}
pub fn runArgs(client: *aws.Client, a: std.mem.Allocator, args: []const []const u8) !void {
    if (args.len != arg_count) return error.InvalidArguments;
    const polls = try std.fmt.parseInt(u32, args[1], 10);
    if (polls == 0) return error.InvalidPollCount;
    const url = try aws.sqs.getQueueUrl(client, a, args[0]);
    for (0..polls) |_| {
        const outcome = try aws.sqs.processOne(client, client.http.allocator, .{ .QueueUrl = url, .WaitTimeSeconds = 5 }, handle);
        switch (outcome) {
            .retry => std.debug.print("Handler rejected job, leaving for retry\n", .{}),
            .empty => std.debug.print("No message\n", .{}),
            .processed => {},
        }
    }
}
