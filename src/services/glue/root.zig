//! Create, get, list and delete Glue Data Catalog databases.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const DatabaseInput = struct { Name: S, Description: ?S = null, LocationUri: ?S = null };
pub const Database = struct { Name: S, Description: ?S = null, LocationUri: ?S = null, CatalogId: ?S = null, CreateTime: ?f64 = null };
pub const ListOptions = struct {
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: ListOptions) !void {
        const size = self.MaxResults orelse return;
        if (size == 0 or size > 100) return error.InvalidLimit;
    }
};
pub const Page = struct { DatabaseList: []const Database, NextToken: ?S = null };
test "Glue database page size must be between 1 and 100 when supplied" {
    try (ListOptions{}).validate();
    try (ListOptions{ .MaxResults = 100 }).validate();
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 0 }).validate());
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 101 }).validate());
}

pub fn createDatabase(c: *Client, a: A, input: DatabaseInput) !void {
    return c.json(a, .CreateDatabase, .{ .DatabaseInput = input }, void);
}

pub fn getDatabase(c: *Client, a: A, name: S) !Database {
    const r = try c.json(a, .GetDatabase, .{ .Name = name }, struct { Database: Database });
    return r.Database;
}

pub fn getDatabases(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    return c.json(a, .GetDatabases, options, Page);
}

pub fn deleteDatabase(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteDatabase, .{ .Name = name }, void);
}
