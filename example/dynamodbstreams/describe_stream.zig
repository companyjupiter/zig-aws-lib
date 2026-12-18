const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const streams = aws.dynamodbstreams;
    var arn: ?[]const u8 = null;
    while (true) {
        const page = try streams.listStreams(client, a, .{ .ExclusiveStartStreamArn = arn });
        for (page.Streams) |stream| {
            var cursor: ?[]const u8 = null;
            var count: usize = 0;
            while (true) {
                const detail = try streams.describeStream(client, a, .{ .StreamArn = stream.StreamArn, .ExclusiveStartShardId = cursor });
                count += detail.Shards.len;
                cursor = detail.LastEvaluatedShardId orelse {
                    std.debug.print("{s} {s} {s}: {d} shards\n", .{ detail.TableName, detail.StreamStatus, detail.StreamViewType, count });
                    break;
                };
            }
        }
        arn = page.LastEvaluatedStreamArn orelse break;
    }
}
