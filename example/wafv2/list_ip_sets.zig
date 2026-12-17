const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.wafv2.listIPSets(client, a, .{});
    std.debug.print("IPSets: {d}\n", .{result.IPSets.len});
}
