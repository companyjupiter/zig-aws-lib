const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const kms = aws.kms;
    const key = try kms.describeKey(client, a, "alias/zig-demo");
    try kms.tagResource(client, a, key.KeyId, &.{.{ .TagKey = "demo-owner", .TagValue = "platform" }});
    std.debug.print("Submitted demo-owner tag for {s}\n", .{key.KeyId});
}
