const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.dax.describeParameterGroups(client, a, .{ .ParameterGroupNames = &.{"zig-demo"} });
    std.debug.print("ParameterGroups: {d}\n", .{result.ParameterGroups.len});
}
