const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const k = aws.kinesis;
    const stream = try k.describeStreamSummary(client, a, "zig-demo");
    var token: ?[]const u8 = null;
    while (true) {
        const page = try k.listStreamConsumers(client, a, .{ .StreamARN = stream.StreamARN, .NextToken = token });
        for (page.Consumers) |item| {
            if (!std.mem.eql(u8, item.ConsumerName, "zig-worker")) continue;
            try k.deregisterStreamConsumer(client, a, item.ConsumerARN);
            std.debug.print("Requested removal of {s}\n", .{item.ConsumerARN});
            return;
        }
        token = page.NextToken orelse break;
    }
    return error.DemoConsumerNotFound;
}
