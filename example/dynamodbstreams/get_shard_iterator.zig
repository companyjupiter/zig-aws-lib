const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const streams = aws.dynamodbstreams;
    var arn: ?[]const u8 = null;
    while (true) {
        const page = try streams.listStreams(client, a, .{ .TableName = "Example", .ExclusiveStartStreamArn = arn });
        for (page.Streams) |stream| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const detail = try streams.describeStream(client, a, .{ .StreamArn = stream.StreamArn, .ExclusiveStartShardId = cursor });
                for (detail.Shards) |shard| {
                    const iterator = try streams.getShardIterator(client, a, stream.StreamArn, shard.ShardId, .TRIM_HORIZON);
                    const sample = try streams.getRecords(client, a, iterator, 1);
                    std.debug.print("{s}: {d} sampled\n", .{ shard.ShardId, sample.Records.len });
                }
                cursor = detail.LastEvaluatedShardId orelse break;
            }
        }
        arn = page.LastEvaluatedStreamArn orelse break;
    }
}
