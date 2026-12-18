const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const k = aws.kinesis;
    const stream = try k.describeStreamSummary(client, a, "zig-demo");
    if (!std.mem.eql(u8, stream.StreamStatus, "ACTIVE")) return error.StreamNotReady;
    const created = try k.registerStreamConsumer(client, a, stream.StreamARN, "zig-worker");
    std.debug.print("{s} {s}\n", .{ created.ConsumerARN, created.ConsumerStatus });
}
