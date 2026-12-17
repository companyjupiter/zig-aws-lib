const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codecommit.listRepositories(client, a, .{});
    std.debug.print("repositories: {d}\n", .{result.repositories.len});
}
