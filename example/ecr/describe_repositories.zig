const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecr.describeRepositories(client, a, .{ .repositoryNames = &.{"zig-demo"} });
    std.debug.print("repositories: {d}\n", .{result.repositories.len});
}
