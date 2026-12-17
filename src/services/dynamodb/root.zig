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

pub const Key = types.Key;
pub const CreateOptions = types.CreateOptions;
pub const Table = types.Table;

fn validateCreate(input: CreateOptions) !void {
    if (input.name.len < 3 or input.name.len > 255) return error.InvalidTableName;
    for (input.name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_.-", ch) == null) return error.InvalidTableName;
    if (input.partition_key.name.len == 0 or input.partition_key.name.len > 255) return error.InvalidKeyName;
    if (input.sort_key) |key| {
        if (key.name.len == 0 or key.name.len > 255) return error.InvalidKeyName;
        if (std.mem.eql(u8, key.name, input.partition_key.name)) return error.DuplicateKey;
    }
}

/// Creates an on-demand table. Wait for ACTIVE before accessing items.
pub fn createTable(c: *api.Client, a: Allocator, input: CreateOptions) !Table {
    try validateCreate(input);
    var attrs: [2]types.Attribute = undefined;
    var schema: [2]types.Schema = undefined;
    const keys = [_]Key{ input.partition_key, input.sort_key orelse input.partition_key };
    const count: usize = if (input.sort_key == null) 1 else 2;
    for (keys[0..count], 0..) |key, i| {
        attrs[i] = .{ .AttributeName = key.name, .AttributeType = @tagName(key.kind) };
        schema[i] = .{ .AttributeName = key.name, .KeyType = if (i == 0) "HASH" else "RANGE" };
    }
    const result = try c.json(a, .CreateTable, .{ .TableName = input.name, .BillingMode = "PAY_PER_REQUEST", .KeySchema = schema[0..count], .AttributeDefinitions = attrs[0..count] }, struct { TableDescription: Table });
    return result.TableDescription;
}
pub const TtlSpecification = struct { Enabled: bool, AttributeName: []const u8 };
pub const TtlDescription = struct { TimeToLiveStatus: []const u8, AttributeName: ?[]const u8 = null };
pub const Backups = struct { ContinuousBackupsStatus: []const u8, PointInTimeRecoveryDescription: ?struct { PointInTimeRecoveryStatus: []const u8 } = null };

fn validateTtl(spec: TtlSpecification) !void {
    const length = try std.unicode.utf8CountCodepoints(spec.AttributeName);
    if (length == 0 or length > 255) return error.InvalidTtlAttribute;
}
/// The returned setting is a request acknowledgement. Check describeTimeToLive for progress.
pub fn updateTimeToLive(c: *api.Client, a: Allocator, name: []const u8, spec: TtlSpecification) !TtlSpecification {
    try validateTtl(spec);
    const reply = try c.json(a, .UpdateTimeToLive, .{ .TableName = name, .TimeToLiveSpecification = spec }, struct { TimeToLiveSpecification: TtlSpecification });
    return reply.TimeToLiveSpecification;
}
pub fn describeTimeToLive(c: *api.Client, a: Allocator, name: []const u8) !TtlDescription {
    const reply = try c.json(a, .DescribeTimeToLive, .{ .TableName = name }, struct { TimeToLiveDescription: TtlDescription });
    return reply.TimeToLiveDescription;
}
pub fn describeContinuousBackups(c: *api.Client, a: Allocator, name: []const u8) !Backups {
    const reply = try c.json(a, .DescribeContinuousBackups, .{ .TableName = name }, struct { ContinuousBackupsDescription: Backups });
    return reply.ContinuousBackupsDescription;
}

pub fn describeTable(c: *api.Client, a: Allocator, name: []const u8) !Table {
    const result = try c.json(a, .DescribeTable, .{ .TableName = name }, struct { Table: Table });
    return result.Table;
}
/// Removes the entire table and all items.
pub fn deleteTable(c: *api.Client, a: Allocator, name: []const u8) !Table {
    const result = try c.json(a, .DeleteTable, .{ .TableName = name }, struct { TableDescription: Table });
    return result.TableDescription;
}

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

test "DynamoDB on-demand table names start at three characters" {
    var input: CreateOptions = .{ .name = "abc", .partition_key = .{ .name = "pk" } };
    try validateCreate(input);
    for ([_][]const u8{ "ab", "a/b", "bad name" }) |name| {
        input.name = name;
        try std.testing.expectError(error.InvalidTableName, validateCreate(input));
    }
}
test "DynamoDB sort and partition keys must differ" {
    var input: CreateOptions = .{ .name = "demo", .partition_key = .{ .name = "pk" }, .sort_key = .{ .name = "sk", .kind = .N } };
    try validateCreate(input);
    input.sort_key = .{ .name = "pk" };
    try std.testing.expectError(error.DuplicateKey, validateCreate(input));
    input.sort_key = .{ .name = "" };
    try std.testing.expectError(error.InvalidKeyName, validateCreate(input));
}

test "DynamoDB TTL attribute length accepts one to 255 characters" {
    var name: [256]u8 = undefined;
    @memset(&name, 'a');
    try validateTtl(.{ .Enabled = true, .AttributeName = name[0..255] });
    try validateTtl(.{ .Enabled = false, .AttributeName = "a" });
    try std.testing.expectError(error.InvalidTtlAttribute, validateTtl(.{ .Enabled = true, .AttributeName = &name }));
    try std.testing.expectError(error.InvalidTtlAttribute, validateTtl(.{ .Enabled = false, .AttributeName = "" }));
}
