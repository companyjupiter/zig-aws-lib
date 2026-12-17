//! Amazon ECR Public repositories and image metadata.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Repository = struct { repositoryArn: S, registryId: S, repositoryName: S, repositoryUri: S };
const Response = struct { repository: Repository };
pub const RepositoryOptions = struct { registryId: ?S = null, repositoryNames: ?[]const S = null, maxResults: ?u32 = null, nextToken: ?S = null };
pub const Repositories = struct { repositories: []const Repository = &.{}, nextToken: ?S = null };
pub const ImageId = struct { imageDigest: ?S = null, imageTag: ?S = null };
pub const ImageOptions = struct { registryId: ?S = null, repositoryName: S, imageIds: ?[]const ImageId = null, maxResults: ?u32 = null, nextToken: ?S = null };
pub const Image = struct { imageDigest: S, imageTags: []const S = &.{}, imageSizeInBytes: ?u64 = null };
pub const Images = struct { imageDetails: []const Image = &.{}, nextToken: ?S = null };

fn validate(filtered: bool, limit: ?u32, token: ?S) !void {
    if (filtered and (limit != null or token != null)) return error.InvalidPagination;
    if (limit) |size| if (size == 0 or size > 1000) return error.InvalidPageSize;
}
pub fn createRepository(c: *Client, a: A, name: S) !Repository {
    const r = try c.json(a, .EcrPublicCreateRepository, .{ .repositoryName = name }, Response);
    return r.repository;
}
pub fn describeRepositories(c: *Client, a: A, options: RepositoryOptions) !Repositories {
    try validate(options.repositoryNames != null, options.maxResults, options.nextToken);
    return c.json(a, .EcrPublicDescribeRepositories, options, Repositories);
}
pub fn describeImages(c: *Client, a: A, options: ImageOptions) !Images {
    try validate(options.imageIds != null, options.maxResults, options.nextToken);
    return c.json(a, .EcrPublicDescribeImages, options, Images);
}
/// Delete an empty repository in the caller's registry.
pub fn deleteRepository(c: *Client, a: A, name: S) !Repository {
    const r = try c.json(a, .EcrPublicDeleteRepository, .{ .repositoryName = name, .force = false }, Response);
    return r.repository;
}

test "ECR Public page limit accepts 1 to 1000" {
    try validate(false, 1, null);
    try validate(false, 1000, "cursor");
    try std.testing.expectError(error.InvalidPageSize, validate(false, 0, null));
    try std.testing.expectError(error.InvalidPageSize, validate(false, 1001, null));
}
test "ECR Public filters exclude pagination" {
    try validate(true, null, null);
    try std.testing.expectError(error.InvalidPagination, validate(true, 10, null));
    try std.testing.expectError(error.InvalidPagination, validate(true, null, "next"));
}
