const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const k = aws.kinesis;
    const stream = try k.describeStreamSummary(client, a, "zig-demo");
    var token: ?[]const u8 = null;
    while (true) {
        const page = try k.listStreamConsumers(client, a, .{ .StreamARN = stream.StreamARN, .NextToken = token });
        for (page.Consumers) |item| {
            const detail = try k.describeStreamConsumer(client, a, item.ConsumerARN);
            std.debug.print("{s}/{s}: {s}, created at {d}\n", .{ stream.StreamName, detail.ConsumerName, detail.ConsumerStatus, detail.ConsumerCreationTimestamp });
        }
        token = page.NextToken orelse break;
    }
}
