const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.wafv2.createIPSet(client, a, .{ .Name = "zig-demo", .Addresses = &.{"192.0.2.0/24"} });
    std.debug.print("Name: {s}\n", .{result.Name});
}
