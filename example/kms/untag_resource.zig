const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const kms = aws.kms;
    const key = try kms.describeKey(client, a, "alias/zig-demo");
    try kms.untagResource(client, a, key.KeyId, &.{"demo-owner"});
    std.debug.print("Requested demo-owner removal for {s}\n", .{key.KeyId});
}
