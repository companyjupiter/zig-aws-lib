const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const group = try aws.resourcegroups.getGroup(client, a, "zig-demo");
    std.debug.print("{s} {s}\n", .{ group.GroupArn, group.Description orelse "(no description)" });
}
