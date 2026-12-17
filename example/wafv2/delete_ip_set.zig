const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.wafv2.deleteIPSet(client, a, .{ .Name = "zig-demo", .Id = "00000000-0000-0000-0000-000000000001", .LockToken = "00000000-0000-0000-0000-000000000002" });
}
