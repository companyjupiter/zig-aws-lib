const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.wafv2.updateIPSet(client, a, .{ .Name = "zig-demo", .Id = "00000000-0000-0000-0000-000000000001", .LockToken = "00000000-0000-0000-0000-000000000002", .Addresses = &.{"198.51.100.0/24"} });
    if (result.len == 0) return error.EmptyResponse;
    std.debug.print("Received bytes: {d}\n", .{result.len});
}
