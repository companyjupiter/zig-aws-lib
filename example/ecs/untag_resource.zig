const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecs.describeClusters(client, a, &.{"zig-demo"});
    if (result.failures.len != 0 or result.clusters.len != 1) return error.ExpectedCluster;
    const arn = result.clusters[0].clusterArn;
    try aws.ecs.untagResource(client, a, arn, &.{"owner"});
    std.debug.print("Removed owner from {s}\n", .{arn});
}
