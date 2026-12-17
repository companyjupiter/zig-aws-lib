const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.workspaces.describeIpGroups(client, a, .{ .MaxResults = 10 });
}
