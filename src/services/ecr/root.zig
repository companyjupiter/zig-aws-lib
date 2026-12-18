//! Amazon ECR private repositories.
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = @import("std").mem.Allocator;
pub const Tag = struct { Key: S, Value: S };
fn validateTagKey(tag_key: S) !void {
    if (tag_key.len == 0) return error.EmptyTagKey;
    if (@import("std").ascii.startsWithIgnoreCase(tag_key, "aws:")) return error.ReservedTagKey;
}
pub fn tagResource(c: *Client, a: A, arn: S, tags: []const Tag) !void {
    if (tags.len == 0) return error.EmptyTags;
    for (tags) |tag| try validateTagKey(tag.Key);
    return c.json(a, .EcrTagResource, .{ .resourceArn = arn, .tags = tags }, void);
}
pub fn untagResource(c: *Client, a: A, arn: S, keys: []const S) !void {
    if (keys.len == 0) return error.EmptyTags;
    for (keys) |k| try validateTagKey(k);
    return c.json(a, .EcrUntagResource, .{ .resourceArn = arn, .tagKeys = keys }, void);
}
pub fn listTagsForResource(c: *Client, a: A, arn: S) ![]const Tag {
    const result = try c.json(a, .EcrListTagsForResource, .{ .resourceArn = arn }, struct { tags: []const Tag = &.{} });
    return result.tags;
}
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

pub const Details = struct { imageDetails: []const struct { imageDigest: S, imageTags: []const S = &.{}, imageSizeInBytes: ?u64 = null }, nextToken: ?S = null };
pub const Scanning = struct { scanType: S, rules: []const struct { scanFrequency: S, repositoryFilters: []const struct { filter: S, filterType: S } } = &.{} };
fn validateOptions(options: ListOptions) !void {
    if (options.maxResults) |limit| if (limit == 0 or limit > 1000) return error.InvalidPageSize;
}
pub fn describeImages(c: *Client, a: A, options: ListOptions) !Details {
    try validateOptions(options);
    const page = try c.json(a, .DescribeImages, options, Details);
    if (page.nextToken) |next| if (@import("std").mem.eql(u8, next, options.nextToken orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn getRegistryScanningConfiguration(c: *Client, a: A) !Scanning {
    return (try c.json(a, .GetRegistryScanningConfiguration, struct {}{}, struct { scanningConfiguration: Scanning })).scanningConfiguration;
}
test "ECR private image pages allow one to 1000 entries" {
    try validateOptions(.{ .repositoryName = "demo", .maxResults = 1000 });
    for ([_]u32{ 0, 1001 }) |limit| try @import("std").testing.expectError(error.InvalidPageSize, validateOptions(.{ .repositoryName = "demo", .maxResults = limit }));
}

test "ECR tag keys reject reserved prefixes" {
    const testing = @import("std").testing;
    try validateTagKey("owner");
    try validateTagKey("aws-demo");
    try testing.expectError(error.EmptyTagKey, validateTagKey(""));
    try testing.expectError(error.ReservedTagKey, validateTagKey("AwS:system"));
}
