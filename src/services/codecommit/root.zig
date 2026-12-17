//! Create, inspect, list and delete CodeCommit repositories.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const CreateOptions = struct { repositoryName: S, repositoryDescription: ?S = null, kmsKeyId: ?S = null };
pub const Repository = struct { repositoryId: S, repositoryName: S, repositoryDescription: ?S = null, defaultBranch: ?S = null, cloneUrlHttp: ?S = null, cloneUrlSsh: ?S = null, Arn: ?S = null };
const Response = struct { repositoryMetadata: Repository };
pub const ListOptions = struct { nextToken: ?S = null, sortBy: ?S = null, order: ?S = null };
pub const Page = struct { repositories: []const Repository, nextToken: ?S = null };
fn validateName(name: S) !void {
    if (name.len == 0 or name.len > 100) return error.InvalidRepositoryName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_' and ch != '.') return error.InvalidRepositoryName;
}
test "CodeCommit names allow dots and underscores but reject paths" {
    const name: [101]u8 = @splat('a');
    try validateName(name[0..100]);
    try validateName("demo_1.zig");
    for ([_]S{ "", "a/b", "bad name", &name }) |bad| try std.testing.expectError(error.InvalidRepositoryName, validateName(bad));
}

pub fn createRepository(c: *Client, a: A, input: CreateOptions) !Repository {
    try validateName(input.repositoryName);
    const r = try c.json(a, .CodeCommitCreateRepository, input, Response);
    return r.repositoryMetadata;
}

pub fn getRepository(c: *Client, a: A, name: S) !Repository {
    try validateName(name);
    const r = try c.json(a, .GetRepository, .{ .repositoryName = name }, Response);
    return r.repositoryMetadata;
}

pub fn listRepositories(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListRepositories, options, Page);
}

pub fn deleteRepository(c: *Client, a: A, name: S) !?S {
    try validateName(name);
    const r = try c.json(a, .CodeCommitDeleteRepository, .{ .repositoryName = name }, struct { repositoryId: ?S = null });
    return r.repositoryId;
}
