const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // This deletes all messages. Verify ownership and contents before running.
    const url = try aws.sqs.getQueueUrl(client, a, "zig-demo");
    try aws.sqs.deleteQueue(client, a, url);
    std.debug.print("Requested deletion of {s}\n", .{url});
}
