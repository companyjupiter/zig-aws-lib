const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.kinesis.putRecord(client, a, "zig-demo", "key", "hello");
    std.debug.print("ShardId: {s}\n", .{result.ShardId});
}
