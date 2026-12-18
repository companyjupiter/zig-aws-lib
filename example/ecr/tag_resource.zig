const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecr.describeRepositories(client, a, .{ .repositoryNames = &.{"zig-demo"} });
    if (result.repositories.len != 1) return error.ExpectedRepository;
    const arn = result.repositories[0].repositoryArn;
    try aws.ecr.tagResource(client, a, arn, &.{.{ .Key = "owner", .Value = "analytics" }});
    std.debug.print("Set owner on {s}\n", .{arn});
}
