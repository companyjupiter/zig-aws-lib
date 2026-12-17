const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const first = try aws.kinesis.describeStreamPage(client, a, "zig-demo", .{ .Limit = 1 });
    if (!first.HasMoreShards) return;
    const next = try aws.kinesis.describeStreamPage(client, a, "zig-demo", .{
        .ExclusiveStartShardId = first.Shards[first.Shards.len - 1].ShardId,
        .Limit = 1,
    });
    for (next.Shards) |shard| std.debug.print("Next shard: {s}\n", .{shard.ShardId});
}
