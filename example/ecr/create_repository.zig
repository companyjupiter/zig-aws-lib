const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecr.createRepository(client, a, "zig-demo");
    std.debug.print("repositoryArn: {s}\n", .{result.repositoryArn});
}
