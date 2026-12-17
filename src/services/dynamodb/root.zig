//! Native DynamoDB JSON. Supply a Zig struct or std.json.Value with the API's
//! field names. Attribute values retain their type tags, including N as a string.
const std = @import("std");
const api = @import("../../core/client.zig");
const Allocator = std.mem.Allocator;
const types = @import("types.zig");
pub const Tables = types.Tables;
pub const Options = types.Options;
pub const Get = types.Get;
pub const Write = types.Write;
pub const Page = types.Page;

pub fn listTables(c: *api.Client, a: Allocator, options: Options) !Tables {
    if (options.Limit == 0 or options.Limit > 100) return error.InvalidPageSize;
    const page = try c.json(a, .ListTables, options, Tables);
    if (page.LastEvaluatedTableName) |cursor| if (std.mem.eql(u8, cursor, options.ExclusiveStartTableName orelse "")) return error.InvalidNextToken;
    return page;
}

pub fn getItem(c: *api.Client, a: Allocator, request: anytype) !Get {
    return c.json(a, .GetItem, request, Get);
}
pub fn putItem(c: *api.Client, a: Allocator, request: anytype) !Write {
    return c.json(a, .PutItem, request, Write);
}
pub fn updateItem(c: *api.Client, a: Allocator, request: anytype) !Write {
    return c.json(a, .UpdateItem, request, Write);
}
pub fn deleteItem(c: *api.Client, a: Allocator, request: anytype) !Write {
    return c.json(a, .DeleteItem, request, Write);
}
pub fn query(c: *api.Client, a: Allocator, request: anytype) !Page {
    return c.json(a, .Query, request, Page);
}
pub fn scan(c: *api.Client, a: Allocator, request: anytype) !Page {
    return c.json(a, .Scan, request, Page);
}

test "DynamoDB request validation never queries the network without an identity" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var client = try api.Client.init(std.testing.allocator, std.testing.io, "us-west-2");
    defer client.deinit();
    try std.testing.expectError(error.InvalidPageSize, listTables(&client, a, .{ .Limit = 101 }));
    inline for (.{ getItem, putItem, updateItem, deleteItem, query, scan }) |call|
        try std.testing.expectError(error.MissingCredentials, call(&client, a, .{ .TableName = "example" }));
}
