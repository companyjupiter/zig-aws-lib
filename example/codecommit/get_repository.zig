const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codecommit.getRepository(client, a, "zig-demo");
    std.debug.print("repositoryId: {s}\n", .{result.repositoryId});
}
