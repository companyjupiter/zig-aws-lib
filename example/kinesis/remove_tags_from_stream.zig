const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.kinesis.removeTagsFromStream(client, a, "zig-demo", &.{"demo-owner"});
    std.debug.print("Removed demo-owner from zig-demo\n", .{});
}
