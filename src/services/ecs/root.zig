//! Create, list, describe and delete ECS clusters.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Tag = struct { key: S, value: S };
fn validateTagKey(tag_key: S) !void {
    if (tag_key.len == 0) return error.EmptyTagKey;
    if (@import("std").ascii.startsWithIgnoreCase(tag_key, "aws:")) return error.ReservedTagKey;
}
pub fn tagResource(c: *Client, a: A, arn: S, tags: []const Tag) !void {
    if (tags.len == 0) return error.EmptyTags;
    for (tags) |tag| try validateTagKey(tag.key);
    return c.json(a, .EcsTagResource, .{ .resourceArn = arn, .tags = tags }, void);
}
pub fn untagResource(c: *Client, a: A, arn: S, keys: []const S) !void {
    if (keys.len == 0) return error.EmptyTags;
    for (keys) |k| try validateTagKey(k);
    return c.json(a, .EcsUntagResource, .{ .resourceArn = arn, .tagKeys = keys }, void);
}
pub fn listTagsForResource(c: *Client, a: A, arn: S) ![]const Tag {
    const result = try c.json(a, .EcsListTagsForResource, .{ .resourceArn = arn }, struct { tags: []const Tag = &.{} });
    return result.tags;
}
pub const Cluster = struct { clusterName: S, clusterArn: S, status: ?S = null, runningTasksCount: ?u32 = null, pendingTasksCount: ?u32 = null, activeServicesCount: ?u32 = null };
const Response = struct { cluster: Cluster };
pub const ListOptions = struct { maxResults: ?u32 = null, nextToken: ?S = null };
pub const Page = struct { clusterArns: []const S = &.{}, nextToken: ?S = null };
pub const Failure = struct { arn: ?S = null, reason: ?S = null, detail: ?S = null };
pub const Batch = struct { clusters: []const Cluster = &.{}, failures: []const Failure = &.{} };
pub const Services = struct { serviceArns: []const S = &.{}, nextToken: ?S = null };
pub const Tasks = struct { taskArns: []const S = &.{}, nextToken: ?S = null };
pub const ServiceBatch = struct { services: []const struct { serviceName: S, serviceArn: S, status: S, desiredCount: u32, runningCount: u32, pendingCount: u32 } = &.{}, failures: []const Failure = &.{} };
fn checkServices(names: []const S) !void {
    if (names.len == 0 or names.len > 10) return error.InvalidBatchSize;
}
fn progress(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn listServices(c: *Client, a: A, cluster: S, options: ListOptions) !Services {
    const page = try c.json(a, .EcsListServices, .{ .cluster = cluster, .maxResults = options.maxResults, .nextToken = options.nextToken }, Services);
    try progress(options.nextToken, page.nextToken);
    return page;
}
pub fn describeServices(c: *Client, a: A, cluster: S, names: []const S) !ServiceBatch {
    try checkServices(names);
    return c.json(a, .EcsDescribeServices, .{ .cluster = cluster, .services = names }, ServiceBatch);
}
/// By default ECS returns tasks with desired status RUNNING.
pub fn listTasks(c: *Client, a: A, cluster: S, options: ListOptions) !Tasks {
    const page = try c.json(a, .EcsListTasks, .{ .cluster = cluster, .maxResults = options.maxResults, .nextToken = options.nextToken }, Tasks);
    try progress(options.nextToken, page.nextToken);
    return page;
}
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
    const page = try c.json(a, .ListClusters, options, Page);
    try progress(options.nextToken, page.nextToken);
    return page;
}

pub fn describeClusters(c: *Client, a: A, clusters: []const S) !Batch {
    try checkClusters(clusters);
    return c.json(a, .DescribeClusters, .{ .clusters = clusters }, Batch);
}

pub fn deleteCluster(c: *Client, a: A, cluster: S) !Cluster {
    const r = try c.json(a, .DeleteCluster, .{ .cluster = cluster }, Response);
    return r.cluster;
}

test "ECS service batches accept one through ten" {
    const names: [11]S = @splat("demo");
    try checkServices(names[0..10]);
    try std.testing.expectError(error.InvalidBatchSize, checkServices(&names));
    try std.testing.expectError(error.InvalidBatchSize, checkServices(&.{}));
}
test "ECS cursors must advance" {
    try progress("a", "b");
    try std.testing.expectError(error.InvalidNextToken, progress("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, progress("a", ""));
}

test "ECS tag keys reject reserved prefixes" {
    const testing = @import("std").testing;
    try validateTagKey("owner");
    try validateTagKey("aws-demo");
    try testing.expectError(error.EmptyTagKey, validateTagKey(""));
    try testing.expectError(error.ReservedTagKey, validateTagKey("AwS:system"));
}
