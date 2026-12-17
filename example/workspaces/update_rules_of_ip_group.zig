const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.workspaces.updateRulesOfIpGroup(client, a, "wsipg-00000001", &.{.{ .ipRule = "198.51.100.0/24" }});
}
