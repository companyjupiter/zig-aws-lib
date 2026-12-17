//! Create, list, describe and delete ECS clusters.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Cluster = struct { clusterName: S, clusterArn: S, status: ?S = null, runningTasksCount: ?u32 = null, pendingTasksCount: ?u32 = null, activeServicesCount: ?u32 = null };
const Response = struct { cluster: Cluster };
pub const ListOptions = struct { maxResults: ?u32 = null, nextToken: ?S = null };
pub const Page = struct { clusterArns: []const S = &.{}, nextToken: ?S = null };
pub const Failure = struct { arn: ?S = null, reason: ?S = null, detail: ?S = null };
pub const Batch = struct { clusters: []const Cluster = &.{}, failures: []const Failure = &.{} };
fn checkClusters(clusters: []const S) !void {
    if (clusters.len == 0 or clusters.len > 100) return error.InvalidBatchSize;
}
test "ECS batch checks the cluster count" {
    const names: [101]S = @splat("demo");
    try checkClusters(names[0..100]);
    try std.testing.expectError(error.InvalidBatchSize, checkClusters(&names));
    try std.testing.expectError(error.InvalidBatchSize, checkClusters(&.{}));
}

pub fn createCluster(c: *Client, a: A, name: S) !Cluster {
    const r = try c.json(a, .CreateCluster, .{ .clusterName = name }, Response);
    return r.cluster;
}

pub fn listClusters(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListClusters, options, Page);
}

pub fn describeClusters(c: *Client, a: A, clusters: []const S) !Batch {
    try checkClusters(clusters);
    return c.json(a, .DescribeClusters, .{ .clusters = clusters }, Batch);
}

pub fn deleteCluster(c: *Client, a: A, cluster: S) !Cluster {
    const r = try c.json(a, .DeleteCluster, .{ .cluster = cluster }, Response);
    return r.cluster;
}
