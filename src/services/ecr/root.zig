//! Amazon ECR private repositories.
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = @import("std").mem.Allocator;
pub const Repository = struct { repositoryArn: S, repositoryName: S, repositoryUri: S, registryId: S };
const Response = struct { repository: Repository };
pub const DescribeOptions = struct { repositoryNames: ?[]const S = null, nextToken: ?S = null, maxResults: ?u32 = null };
pub const Repositories = struct { repositories: []const Repository, nextToken: ?S = null };
pub const ImageId = struct { imageDigest: ?S = null, imageTag: ?S = null };
pub const ListOptions = struct { repositoryName: S, nextToken: ?S = null, maxResults: ?u32 = null };
pub const Images = struct { imageIds: []const ImageId, nextToken: ?S = null };

pub fn createRepository(c: *Client, a: A, name: S) !Repository {
    const response = try c.json(a, .CreateRepository, .{ .repositoryName = name }, Response);
    return response.repository;
}
pub fn describeRepositories(c: *Client, a: A, options: DescribeOptions) !Repositories {
    if (options.repositoryNames != null and (options.nextToken != null or options.maxResults != null)) return error.InvalidPagination;
    return c.json(a, .DescribeRepositories, options, Repositories);
}
/// Never force deletion of images.
pub fn deleteRepository(c: *Client, a: A, name: S) !Repository {
    const response = try c.json(a, .DeleteRepository, .{ .repositoryName = name }, Response);
    return response.repository;
}
pub fn listImages(c: *Client, a: A, options: ListOptions) !Images {
    return c.json(a, .ListImages, options, Images);
}
