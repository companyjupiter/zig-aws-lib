const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.kinesis.getShardIterator(client, a, "zig-demo", "shardId-000000000000");
}
