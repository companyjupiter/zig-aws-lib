const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecr.describeRepositories(client, a, .{ .repositoryNames = &.{"zig-demo"} });
    if (result.repositories.len != 1) return error.ExpectedRepository;
    const arn = result.repositories[0].repositoryArn;
    try aws.ecr.untagResource(client, a, arn, &.{"owner"});
    std.debug.print("Removed owner from {s}\n", .{arn});
}
