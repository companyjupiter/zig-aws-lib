//! Create, get, list and delete Glue Data Catalog databases.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Column = struct { Name: S, Type: ?S = null };
pub const Table = struct { Name: S, TableType: ?S = null, StorageDescriptor: ?struct { Columns: []const Column = &.{}, Location: ?S = null } = null, PartitionKeys: []const Column = &.{} };
pub const Tables = struct { TableList: []const Table = &.{}, NextToken: ?S = null };
pub const Partitions = struct { Partitions: []const struct { Values: []const S } = &.{}, NextToken: ?S = null };
pub const PartitionOptions = struct { MaxResults: u32 = 100, NextToken: ?S = null };
fn checkPartitionLimit(limit: u32) !void {
    if (limit == 0 or limit > 1000) return error.InvalidLimit;
}
fn progress(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn getTables(c: *Client, a: A, db: S, options: ListOptions) !Tables {
    try options.validate();
    const page = try c.json(a, .GetTables, .{ .DatabaseName = db, .NextToken = options.NextToken, .MaxResults = options.MaxResults }, Tables);
    try progress(options.NextToken, page.NextToken);
    return page;
}
pub fn getTable(c: *Client, a: A, db: S, name: S) !Table {
    return (try c.json(a, .GetTable, .{ .DatabaseName = db, .Name = name }, struct { Table: Table })).Table;
}
pub fn getPartitions(c: *Client, a: A, db: S, name: S, options: PartitionOptions) !Partitions {
    try checkPartitionLimit(options.MaxResults);
    const page = try c.json(a, .GetPartitions, .{ .DatabaseName = db, .TableName = name, .NextToken = options.NextToken, .MaxResults = options.MaxResults, .ExcludeColumnSchema = true }, Partitions);
    try progress(options.NextToken, page.NextToken);
    return page;
}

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
    const page = try c.json(a, .GetDatabases, options, Page);
    try progress(options.NextToken, page.NextToken);
    return page;
}

pub fn deleteDatabase(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteDatabase, .{ .Name = name }, void);
}

test "Glue partition pages allow up to 1000 entries" {
    try checkPartitionLimit(1000);
    try std.testing.expectError(error.InvalidLimit, checkPartitionLimit(1001));
    try std.testing.expectError(error.InvalidLimit, checkPartitionLimit(0));
}
test "Glue catalog tokens advance" {
    try progress("a", "b");
    try std.testing.expectError(error.InvalidNextToken, progress("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, progress("a", ""));
}
