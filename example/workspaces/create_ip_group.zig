const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.workspaces.createIpGroup(client, a, .{ .GroupName = "zig-demo", .UserRules = &.{.{ .ipRule = "192.0.2.0/24" }} });
}
