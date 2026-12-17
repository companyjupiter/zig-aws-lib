const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecr.listImages(client, a, .{ .repositoryName = "zig-demo" });
    std.debug.print("imageIds: {d}\n", .{result.imageIds.len});
}
