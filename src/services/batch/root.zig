//! AWS Batch queue and compute inventory.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Options = struct { maxResults: u32 = 100, nextToken: ?S = null };
pub const Queues = struct { jobQueues: []const struct { jobQueueName: S, jobQueueArn: S, state: S, priority: i32, computeEnvironmentOrder: []const struct { order: i32, computeEnvironment: S } = &.{} } = &.{}, nextToken: ?S = null };
pub const Environments = struct { computeEnvironments: []const struct { computeEnvironmentName: S, computeEnvironmentArn: S, state: ?S = null, status: ?S = null } = &.{}, nextToken: ?S = null };
pub const Definitions = struct { jobDefinitions: []const struct { jobDefinitionName: S, jobDefinitionArn: S, revision: i32, status: S } = &.{}, nextToken: ?S = null };
fn validateLimit(limit: u32) !void {
    if (limit == 0 or limit > 100) return error.InvalidPageSize;
}
fn checkToken(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn describeJobQueues(c: *Client, a: A, options: Options) !Queues {
    try validateLimit(options.maxResults);
    const page = try c.jsonAt(a, .DescribeJobQueues, "/v1/describejobqueues", options, Queues);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}
pub fn describeComputeEnvironments(c: *Client, a: A, options: Options) !Environments {
    try validateLimit(options.maxResults);
    const page = try c.jsonAt(a, .DescribeComputeEnvironments, "/v1/describecomputeenvironments", options, Environments);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}
pub fn describeJobDefinitions(c: *Client, a: A, options: Options) !Definitions {
    try validateLimit(options.maxResults);
    const page = try c.jsonAt(a, .DescribeJobDefinitions, "/v1/describejobdefinitions", options, Definitions);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}
test "Batch inventory permits one through 100 records" {
    try validateLimit(1);
    try validateLimit(100);
    try std.testing.expectError(error.InvalidPageSize, validateLimit(0));
    try std.testing.expectError(error.InvalidPageSize, validateLimit(101));
}
test "Batch cursors must advance" {
    try checkToken("a", "b");
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", ""));
}
