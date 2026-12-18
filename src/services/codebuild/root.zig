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

pub const Build = struct { id: S, projectName: S, buildStatus: S, currentPhase: ?S = null };
pub const BuildIds = struct { ids: []const S = &.{}, nextToken: ?S = null };
pub const Builds = struct { builds: []const Build = &.{}, buildsNotFound: []const S = &.{} };
fn checkCursor(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
/// Starts one build. Do not retry blindly after a timeout.
pub fn startBuild(c: *Client, a: A, project: S) !Build {
    if (project.len == 0) return error.InvalidProject;
    return (try c.json(a, .StartBuild, .{ .projectName = project }, struct { build: Build })).build;
}
pub const BuildOptions = struct { sortOrder: enum { ASCENDING, DESCENDING } = .DESCENDING, nextToken: ?S = null };
pub fn listBuilds(c: *Client, a: A, options: BuildOptions) !BuildIds {
    const page = try c.json(a, .ListBuilds, options, BuildIds);
    try checkCursor(options.nextToken, page.nextToken);
    return page;
}
pub fn listBuildsForProject(c: *Client, a: A, project: S, next: ?S) !BuildIds {
    if (project.len == 0) return error.InvalidProject;
    const page = try c.json(a, .ListBuildsForProject, .{ .projectName = project, .nextToken = next }, BuildIds);
    try checkCursor(next, page.nextToken);
    return page;
}
pub fn batchGetBuilds(c: *Client, a: A, ids: []const S) !Builds {
    try checkNames(ids);
    return c.json(a, .BatchGetBuilds, .{ .ids = ids }, Builds);
}
pub fn createProject(c: *Client, a: A, options: CreateOptions) !Project {
    const result = try c.json(a, .CreateProject, options, struct { project: Project });
    return result.project;
}
pub fn listProjects(c: *Client, a: A, next: ?S) !Page {
    const page = try c.json(a, .ListProjects, .{ .nextToken = next }, Page);
    try checkCursor(next, page.nextToken);
    return page;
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

test "CodeBuild listing cursors advance" {
    try checkCursor(null, null);
    try checkCursor("a", "b");
    try std.testing.expectError(error.InvalidNextToken, checkCursor("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkCursor("a", ""));
}

test "CodeBuild account listing serializes descending order without a null token" {
    const json = @import("../../protocol/json.zig");
    const a = std.testing.allocator;
    const body = try json.encode(a, BuildOptions{});
    defer a.free(body);
    try std.testing.expectEqualStrings("{\"sortOrder\":\"DESCENDING\"}", body);
}
