const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var cursor = aws.kinesis.ShardCursor{ .stream = "zig-demo" };
    while (true) {
        const page = try aws.kinesis.listShards(client, a, cursor);
        for (page.Shards) |shard| std.debug.print("{s}\n", .{shard.ShardId});
        cursor = .{ .token = page.NextToken orelse break };
    }
}
