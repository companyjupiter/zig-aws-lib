//! Find resources by tag and list tag keys and values.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Tag = struct { Key: S, Value: S };
pub const Mapping = struct { ResourceARN: S, Tags: []const Tag = &.{} };
pub const Resources = struct { ResourceTagMappingList: []const Mapping, PaginationToken: ?S = null };
pub const Keys = struct { TagKeys: []const S, PaginationToken: ?S = null };
pub const Values = struct { TagValues: []const S, PaginationToken: ?S = null };
pub const TagFilter = struct { Key: S, Values: ?[]const S = null };
/// Stop paging when PaginationToken is absent or empty.
pub const Filters = struct {
    TagFilters: ?[]const TagFilter = null,
    ResourceTypeFilters: ?[]const S = null,
    ResourcesPerPage: ?u32 = null,
    PaginationToken: ?S = null,
    fn validate(self: Filters) !void {
        if (self.ResourcesPerPage) |size| if (size == 0 or size > 100) return error.InvalidLimit;
        if (self.TagFilters) |filters| {
            if (filters.len > 50) return error.TooManyFilters;
            for (filters) |filter| if (filter.Values) |values| if (values.len > 20) return error.TooManyValues;
        }
    }
};
test "Tagging resource search checks page and filter limits" {
    const values: [21]S = @splat("demo");
    try (Filters{ .ResourcesPerPage = 100, .TagFilters = &.{.{ .Key = "k", .Values = values[0..20] }} }).validate();
    try std.testing.expectError(error.TooManyValues, (Filters{ .TagFilters = &.{.{ .Key = "k", .Values = &values }} }).validate());
    try std.testing.expectError(error.InvalidLimit, (Filters{ .ResourcesPerPage = 101 }).validate());
    try std.testing.expectError(error.InvalidLimit, (Filters{ .ResourcesPerPage = 0 }).validate());
}

pub fn getResources(c: *Client, a: A, options: Filters) !Resources {
    try options.validate();
    return c.json(a, .GetResources, options, Resources);
}

pub fn getTagKeys(c: *Client, a: A, token: ?S) !Keys {
    return c.json(a, .GetTagKeys, .{ .PaginationToken = token }, Keys);
}

pub fn getTagValues(c: *Client, a: A, key: S, token: ?S) !Values {
    return c.json(a, .GetTagValues, .{ .Key = key, .PaginationToken = token }, Values);
}
