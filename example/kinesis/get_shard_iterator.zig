const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.kinesis.getShardIterator(client, a, "zig-demo", "shardId-000000000000");
    if (result.len == 0) return error.EmptyResponse;
    std.debug.print("Received bytes: {d}\n", .{result.len});
}
