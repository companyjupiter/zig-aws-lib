const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.dax.createParameterGroup(client, a, .{ .ParameterGroupName = "zig-demo", .Description = "Demo" });
    std.debug.print("ParameterGroupName: {s}\n", .{result.ParameterGroupName});
}
