const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const streams = aws.dynamodbstreams;
    var arn: ?[]const u8 = null;
    while (true) {
        const page = try streams.listStreams(client, a, .{ .ExclusiveStartStreamArn = arn });
        for (page.Streams) |stream| {
            std.debug.print("{s} {s}\n", .{ stream.TableName, stream.StreamArn });
        }
        arn = page.LastEvaluatedStreamArn orelse break;
    }
}
