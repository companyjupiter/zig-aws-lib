const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecs.describeClusters(client, a, &.{"zig-demo"});
    if (result.failures.len != 0 or result.clusters.len != 1) return error.ExpectedCluster;
    const arn = result.clusters[0].clusterArn;
    try aws.ecs.tagResource(client, a, arn, &.{.{ .key = "owner", .value = "analytics" }});
    std.debug.print("Set owner on {s}\n", .{arn});
}
