//! Create, inspect, list and delete CodeCommit repositories.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Branches = struct { branches: []const S = &.{}, nextToken: ?S = null };
pub const Branch = struct { branchName: S, commitId: S };
pub const Commit = struct { commitId: S, treeId: S, parents: []const S = &.{}, message: ?S = null };
fn progress(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn listBranches(c: *Client, a: A, repo: S, token: ?S) !Branches {
    try validateName(repo);
    const page = try c.json(a, .ListBranches, .{ .repositoryName = repo, .nextToken = token }, Branches);
    try progress(token, page.nextToken);
    return page;
}
pub fn getBranch(c: *Client, a: A, repo: S, name: S) !Branch {
    try validateName(repo);
    if (name.len == 0) return error.InvalidBranch;
    return (try c.json(a, .GetBranch, .{ .repositoryName = repo, .branchName = name }, struct { branch: Branch })).branch;
}
pub fn getCommit(c: *Client, a: A, repo: S, id: S) !Commit {
    try validateName(repo);
    if (id.len == 0) return error.InvalidCommit;
    return (try c.json(a, .GetCommit, .{ .repositoryName = repo, .commitId = id }, struct { commit: Commit })).commit;
}
pub const RepositoryError = struct { repositoryId: ?S = null, repositoryName: ?S = null, errorCode: ?S = null, errorMessage: ?S = null };
pub const RepositoryBatch = struct {
    repositories: []const Repository = &.{},
    repositoriesNotFound: []const S = &.{},
    errors: []const RepositoryError = &.{},
};
fn checkRepositoryBatch(names: []const S) !void {
    if (names.len == 0 or names.len > 25) return error.InvalidBatchSize;
    for (names) |name| try validateName(name);
}
/// Check repositoriesNotFound and errors even when the request succeeded.
pub fn batchGetRepositories(c: *Client, a: A, names: []const S) !RepositoryBatch {
    try checkRepositoryBatch(names);
    return c.json(a, .BatchGetRepositories, .{ .repositoryNames = names }, RepositoryBatch);
}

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
    const page = try c.json(a, .ListRepositories, options, Page);
    try progress(options.nextToken, page.nextToken);
    return page;
}

pub fn deleteRepository(c: *Client, a: A, name: S) !?S {
    try validateName(name);
    const r = try c.json(a, .CodeCommitDeleteRepository, .{ .repositoryName = name }, struct { repositoryId: ?S = null });
    return r.repositoryId;
}

test "CodeCommit listing cursors advance" {
    try progress("a", "b");
    try std.testing.expectError(error.InvalidNextToken, progress("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, progress("a", ""));
}

test "CodeCommit metadata batches accept one to 25 names" {
    var names: [26]S = undefined;
    @memset(&names, "demo");
    try checkRepositoryBatch(names[0..25]);
    try std.testing.expectError(error.InvalidBatchSize, checkRepositoryBatch(&names));
    try std.testing.expectError(error.InvalidBatchSize, checkRepositoryBatch(&.{}));
    try std.testing.expectError(error.InvalidRepositoryName, checkRepositoryBatch(&.{ "ok", "bad/path" }));
}
