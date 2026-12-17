const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.dax.describeParameters(client, a, .{ .ParameterGroupName = "zig-demo" });
    std.debug.print("Parameters: {d}\n", .{result.Parameters.len});
}
