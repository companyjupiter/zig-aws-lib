const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codepipeline.listActionTypes(client, a, .{ .actionOwnerFilter = "Custom" });
    std.debug.print("actionTypes: {d}\n", .{result.actionTypes.len});
}
