const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.createQueue(client, a, "zig-demo");
    std.debug.print("Queue {s}\n", .{url});
}
