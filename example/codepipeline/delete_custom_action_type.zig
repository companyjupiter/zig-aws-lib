const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.codepipeline.deleteCustomActionType(client, a, .{ .category = "Build", .provider = "ZigBuild", .version = "1" });
}
