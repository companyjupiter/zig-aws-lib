const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.kinesis.describeStreamSummary(client, a, "zig-demo");
    std.debug.print("{s} {s}, {d} open shards\n", .{ info.StreamARN, info.StreamStatus, info.OpenShardCount });
}
