const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.getQueueUrl(client, a, "zig-demo");
    try aws.sqs.untagQueue(client, a, url, &.{"team"});
    std.debug.print("Removed team tag from {s}\n", .{url});
}
