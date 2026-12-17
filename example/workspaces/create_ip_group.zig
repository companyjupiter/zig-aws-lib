const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.workspaces.createIpGroup(client, a, .{ .GroupName = "zig-demo", .UserRules = &.{.{ .ipRule = "192.0.2.0/24" }} });
    std.debug.print("createIpGroup result: {s}\n", .{result});
}
