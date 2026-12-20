//! AWS BCM Data Exports table metadata. Returned values belong to the caller's allocator.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const PropertyMap = std.json.ArrayHashMap(S);
pub const Property = struct {
    Name: ?S = null,
    Description: ?S = null,
    DefaultValue: ?S = null,
    ValidValues: ?[]const S = null,
};
pub const Table = struct {
    TableName: ?S = null,
    Description: ?S = null,
    TableProperties: ?[]const Property = null,
};
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Tables = struct { Tables: ?[]const Table = null, NextToken: ?S = null };
pub const Column = struct { Name: ?S = null, Type: ?S = null, Description: ?S = null };
pub const TableSchema = struct {
    TableName: ?S = null,
    Description: ?S = null,
    Schema: ?[]const Column = null,
    TableProperties: ?PropertyMap = null,
};
pub const GetOptions = struct { TableName: S, TableProperties: ?PropertyMap = null };

fn validateList(options: ListOptions) !void {
    if (options.MaxResults) |n| if (n == 0 or n > 300) return error.InvalidLimit;
    if (options.NextToken) |token| if (token.len > 8192) return error.InvalidNextToken;
}

/// Returns one page; pass the returned token to fetch the next page.
pub fn listTables(c: *Client, a: A, options: ListOptions) !Tables {
    try validateList(options);
    const page = try c.json(a, .BcmDataExportsListTables, options, Tables);
    if (page.NextToken) |token| if (token.len != 0 and std.mem.eql(u8, token, options.NextToken orelse "")) return error.InvalidNextToken;
    return page;
}

/// Returns columns, data types, descriptions and effective properties for a table.
pub fn getTable(c: *Client, a: A, options: GetOptions) !TableSchema {
    if (options.TableName.len > 1024) return error.InvalidTableName;
    return c.json(a, .BcmDataExportsGetTable, options, TableSchema);
}

test "BCM Data Exports validates page bounds" {
    try validateList(.{ .MaxResults = 1 });
    try validateList(.{ .MaxResults = 300 });
    try std.testing.expectError(error.InvalidLimit, validateList(.{ .MaxResults = 0 }));
    try std.testing.expectError(error.InvalidLimit, validateList(.{ .MaxResults = 301 }));
}

test "BCM Data Exports uses global JSON endpoint" {
    const op = @import("../../core/operations.zig").Operation.BcmDataExportsGetTable;
    const host = try op.host(std.testing.allocator, "eu-west-1");
    defer std.testing.allocator.free(host);
    try std.testing.expectEqualStrings("bcm-data-exports.us-east-1.api.aws", host);
    try std.testing.expectEqualStrings("us-east-1", op.region("eu-west-1"));
    try std.testing.expectEqualStrings("AWSBillingAndCostManagementDataExports.GetTable", op.target().?);
}
