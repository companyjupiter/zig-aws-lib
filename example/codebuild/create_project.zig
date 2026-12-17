const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codebuild.createProject(client, a, .{ .name = "zig-demo", .serviceRole = "arn:aws:iam::123456789012:role/demo", .source = .{ .type = "NO_SOURCE", .buildspec = "version: 0.2\nphases:\n  build:\n    commands: [echo hello]" }, .environment = .{ .image = "aws/codebuild/standard:7.0" } });
    std.debug.print("name: {s}\n", .{result.name});
}
