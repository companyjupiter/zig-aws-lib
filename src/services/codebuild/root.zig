//! AWS CodeBuild project management.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Source = struct { type: S, location: ?S = null, buildspec: ?S = null };
pub const Environment = struct { type: S = "LINUX_CONTAINER", image: S, computeType: S = "BUILD_GENERAL1_SMALL" };
pub const Artifacts = struct { type: S = "NO_ARTIFACTS", location: ?S = null };
pub const CreateOptions = struct { name: S, serviceRole: S, source: Source, environment: Environment, artifacts: Artifacts = .{} };
pub const Project = struct { name: S, arn: S, serviceRole: S, source: Source, environment: Environment };
pub const Page = struct { projects: []const S = &.{}, nextToken: ?S = null };
pub const Batch = struct { projects: []const Project = &.{}, projectsNotFound: []const S = &.{} };

pub fn createProject(c: *Client, a: A, options: CreateOptions) !Project {
    const result = try c.json(a, .CreateProject, options, struct { project: Project });
    return result.project;
}
pub fn listProjects(c: *Client, a: A, next: ?S) !Page {
    return c.json(a, .ListProjects, .{ .nextToken = next }, Page);
}
fn checkNames(names: []const S) !void {
    if (names.len == 0 or names.len > 100) return error.InvalidBatchSize;
}
pub fn batchGetProjects(c: *Client, a: A, names: []const S) !Batch {
    try checkNames(names);
    return c.json(a, .BatchGetProjects, .{ .names = names }, Batch);
}
pub fn deleteProject(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteProject, .{ .name = name }, void);
}
test "CodeBuild project batch accepts one to 100 names" {
    const names: [101]S = @splat("demo");
    try checkNames(names[0..100]);
    try checkNames(names[0..1]);
    try std.testing.expectError(error.InvalidBatchSize, checkNames(&names));
    try std.testing.expectError(error.InvalidBatchSize, checkNames(&.{}));
}
