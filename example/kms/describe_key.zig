const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.kms.describeKey(client, a, "alias/zig-demo");
    std.debug.print("{s} enabled={} usage={s}\n", .{ info.Arn, info.Enabled, info.KeyUsage });
}
