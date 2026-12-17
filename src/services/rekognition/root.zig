//! Create, describe, list and delete Rekognition collections.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Created = struct { CollectionArn: S, StatusCode: u32, FaceModelVersion: ?S = null };
pub const Collection = struct { CollectionARN: S, FaceCount: u64, UserCount: ?u64 = null, CreationTimestamp: ?f64 = null, FaceModelVersion: ?S = null };
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Page = struct { CollectionIds: []const S = &.{}, NextToken: ?S = null, FaceModelVersions: []const S = &.{} };
fn validate(id: S) !void {
    if (id.len == 0 or id.len > 255) return error.InvalidCollectionId;
    for (id) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '_' and ch != '-' and ch != '.') return error.InvalidCollectionId;
}
test "Rekognition collection identifiers allow punctuation and enforce length" {
    const id: [256]u8 = @splat('a');
    try validate(id[0..255]);
    try validate("a_B-1.2");
    try std.testing.expectError(error.InvalidCollectionId, validate(&id));
    try std.testing.expectError(error.InvalidCollectionId, validate(""));
    try std.testing.expectError(error.InvalidCollectionId, validate("a/b"));
}

pub fn createCollection(c: *Client, a: A, id: S) !Created {
    try validate(id);
    return c.json(a, .CreateCollection, .{ .CollectionId = id }, Created);
}

pub fn describeCollection(c: *Client, a: A, id: S) !Collection {
    try validate(id);
    return c.json(a, .DescribeCollection, .{ .CollectionId = id }, Collection);
}

pub fn listCollections(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListCollections, options, Page);
}

pub fn deleteCollection(c: *Client, a: A, id: S) !u32 {
    try validate(id);
    const r = try c.json(a, .DeleteCollection, .{ .CollectionId = id }, struct { StatusCode: u32 });
    return r.StatusCode;
}
