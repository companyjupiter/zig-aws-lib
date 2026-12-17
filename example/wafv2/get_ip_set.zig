const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.wafv2.getIPSet(client, a, .{ .Name = "zig-demo", .Id = "00000000-0000-0000-0000-000000000001" });
    for (result.IPSet.Addresses) |address| std.debug.print("{s}\n", .{address});
}
