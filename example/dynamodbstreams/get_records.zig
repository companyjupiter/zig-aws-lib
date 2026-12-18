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
                    var iterator = try streams.getShardIterator(client, a, stream.StreamArn, shard.ShardId, .TRIM_HORIZON);
                    var inserted: usize = 0;
                    var modified: usize = 0;
                    var removed: usize = 0;
                    var last: ?[]const u8 = null;
                    for (0..3) |i| {
                        if (i != 0) try client.http.io.sleep(.fromMilliseconds(500), .awake);
                        const batch = try streams.getRecords(client, a, iterator, 100);
                        for (batch.Records) |change| {
                            if (std.mem.eql(u8, change.eventName, "INSERT")) inserted += 1 else if (std.mem.eql(u8, change.eventName, "MODIFY")) modified += 1 else if (std.mem.eql(u8, change.eventName, "REMOVE")) removed += 1 else return error.UnknownChange;
                            last = change.dynamodb.SequenceNumber;
                        }
                        iterator = batch.NextShardIterator orelse break;
                    }
                    std.debug.print("{s} {s} inserts={d} updates={d} deletes={d} checkpoint={s}\n", .{ stream.StreamArn, shard.ShardId, inserted, modified, removed, last orelse "none" });
                }
                cursor = detail.LastEvaluatedShardId orelse break;
            }
        }
        arn = page.LastEvaluatedStreamArn orelse break;
    }
}
