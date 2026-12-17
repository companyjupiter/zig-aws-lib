const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codebuild.batchGetProjects(client, a, &.{"zig-demo"});
    std.debug.print("projects: {d}\n", .{result.projects.len});
}
