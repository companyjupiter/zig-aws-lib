const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.workspaces.describeIpGroups(client, a, .{ .MaxResults = 10 });
    std.debug.print("Result: {d}\n", .{result.Result.len});
}
