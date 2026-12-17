const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.kinesisvideo.describeStream(client, a, "zig-demo");
    std.debug.print("{s} {s}, retention {d}h\n", .{ info.StreamARN, info.Status, info.DataRetentionInHours });
}
