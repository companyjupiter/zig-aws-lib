//! SSM JSON 1.1. Caller owns the arena and all returned parameter strings.
const std = @import("std");
const api = @import("../../core/client.zig");
const Pages = @import("../../core/pages.zig").Pages;
const S = []const u8;
pub const Parameter = struct { Name: S, Value: S, Type: S };

pub const Revision = struct { Name: S, Version: i64, LastModifiedDate: f64, Labels: []const S = &.{} };
pub const History = struct { Parameters: []const Revision = &.{}, NextToken: ?S = null };
fn verifyRevision(name: S, row: Revision) !void {
    try verifyName(name, row.Name);
    if (row.Version < 1) return error.InvalidVersion;
}
/// Omits values from the result. SSM still sends values on the wire.
pub fn getParameterHistory(c: *api.Client, a: std.mem.Allocator, name: S, options: InventoryOptions) !History {
    try validateWriteName(name);
    try checkInventorySize(options.MaxResults);
    const page = try c.json(a, .SsmGetParameterHistory, .{ .Name = name, .WithDecryption = false, .MaxResults = options.MaxResults, .NextToken = options.NextToken }, History);
    for (page.Parameters) |row| try verifyRevision(name, row);
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, options.NextToken orelse "")) return error.InvalidNextToken;
    return page;
}
pub const Metadata = struct { Name: S, Type: S, Version: ?i64 = null, Tier: ?S = null };
pub const InventoryOptions = struct { NextToken: ?S = null, MaxResults: u32 = 50 };
pub const Inventory = struct { Parameters: []const Metadata = &.{}, NextToken: ?S = null };
pub const Tag = struct { Key: S, Value: S };

fn checkInventorySize(size: u32) !void {
    if (size == 0 or size > 50) return error.InvalidPageSize;
}
/// Returns metadata without parameter values.
pub fn describeParameters(c: *api.Client, a: std.mem.Allocator, options: InventoryOptions) !Inventory {
    try checkInventorySize(options.MaxResults);
    const page = try c.json(a, .SsmDescribeParameters, options, Inventory);
    if (page.NextToken) |token| if (token.len == 0 or std.mem.eql(u8, token, options.NextToken orelse "")) return error.InvalidNextToken;
    return page;
}
/// Iterates over the pages of describeParameters. `gpa` holds only the token. Call `deinit` when done.
pub fn describeParametersPages(c: *api.Client, gpa: std.mem.Allocator, options: InventoryOptions) Pages(describeParameters, "NextToken", "NextToken") {
    return .init(c, gpa, .{options});
}
/// ListTagsForResource scoped to Parameter Store names.
pub fn listParameterTags(c: *api.Client, a: std.mem.Allocator, name: S) ![]const Tag {
    try validateWriteName(name);
    const reply = try c.json(a, .SsmListTagsForResource, .{ .ResourceType = "Parameter", .ResourceId = name }, struct { TagList: []const Tag = &.{} });
    return reply.TagList;
}

pub const PutOptions = struct {
    Name: S,
    Value: S,
    Type: enum { String, StringList, SecureString },
    Overwrite: bool = false,
    KeyId: ?S = null,
};

fn validateWriteName(name: S) !void {
    if (name.len == 0 or name.len > 2048) return error.InvalidParameterName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "/_.-", ch) == null) return error.InvalidParameterName;
}

/// Creates a parameter by default. Explicitly set Overwrite to update one.
/// Use SecureString for secrets. KeyId selects the KMS key for SecureString.
pub fn putParameter(c: *api.Client, a: std.mem.Allocator, input: PutOptions) !i64 {
    try validateWriteName(input.Name);
    if (input.KeyId != null and input.Type != .SecureString) return error.UnexpectedKeyId;
    const result = try c.json(a, .PutParameter, .{ .Name = input.Name, .Value = input.Value, .Type = @tagName(input.Type), .Overwrite = input.Overwrite, .KeyId = input.KeyId }, struct { Version: i64 });
    return result.Version;
}

pub fn deleteParameter(c: *api.Client, a: std.mem.Allocator, name: S) !void {
    try validateWriteName(name);
    return c.json(a, .DeleteParameter, .{ .Name = name }, void);
}

pub fn getParameter(c: *api.Client, a: std.mem.Allocator, name: S, decrypt: bool) !S {
    const response = try c.json(a, .GetParameter, .{ .Name = name, .WithDecryption = decrypt }, struct { Parameter: struct { Name: S, Value: S } });
    try verifyName(name, response.Parameter.Name);
    return response.Parameter.Value;
}

pub const ParameterBatch = struct { Parameters: []const Parameter = &.{}, InvalidParameters: []const S = &.{} };
fn checkBatch(names: []const S) !void {
    if (names.len == 0 or names.len > 10) return error.InvalidParameterCount;
    for (names) |name| if (name.len == 0) return error.InvalidParameterName;
}
/// Results can arrive out of request order. Check InvalidParameters for partial success.
pub fn getParameters(c: *api.Client, a: std.mem.Allocator, names: []const S, decrypt: bool) !ParameterBatch {
    try checkBatch(names);
    return c.json(a, .GetParameters, .{ .Names = names, .WithDecryption = decrypt }, ParameterBatch);
}

pub fn getParametersByPath(c: *api.Client, a: std.mem.Allocator, path: S, decrypt: bool) ![]const Parameter {
    const Page = struct { Parameters: []const Parameter, NextToken: ?S = null };
    var params: std.ArrayList(Parameter) = .empty;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    var next: ?S = null;
    for (0..1024) |_| {
        const page = try c.json(a, .GetParametersByPath, .{ .Path = path, .Recursive = true, .WithDecryption = decrypt, .NextToken = next }, Page);
        try params.appendSlice(a, page.Parameters);
        // A filtered page may be empty and still have a continuation token.
        const token = page.NextToken orelse return params.items;
        if (token.len == 0 or (try seen.getOrPut(a, token)).found_existing) return error.InvalidNextToken;
        next = token;
    }
    return error.TooManyPages;
}

fn verifyName(requested: S, received: S) !void {
    if (!std.mem.eql(u8, requested, received)) return error.InvalidParameter;
}

test "SSM parameter names must match the request exactly" {
    try verifyName("/app/config", "/app/config");
    try std.testing.expectError(error.InvalidParameter, verifyName("/app/config", "/app/config-old"));
}

test "SSM writes require a valid name and restrict KMS keys to encrypted parameters" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var client = try api.Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    for ([_]S{ "", "bad name", "/app:key" }) |name| try std.testing.expectError(error.InvalidParameterName, deleteParameter(&client, a, name));
    var input: PutOptions = .{ .Name = "/app/feature_flag-v1.0", .Type = .String, .Value = "on", .KeyId = "alias/demo" };
    try std.testing.expect(!input.Overwrite);
    try std.testing.expectError(error.UnexpectedKeyId, putParameter(&client, a, input));
    input.Type = .SecureString;
    try std.testing.expectError(error.MissingCredentials, putParameter(&client, a, input));
}

test "SSM metadata page size accepts one through fifty" {
    try checkInventorySize(1);
    try checkInventorySize(50);
    try std.testing.expectError(error.InvalidPageSize, checkInventorySize(0));
    try std.testing.expectError(error.InvalidPageSize, checkInventorySize(51));
}

test "SSM batch supports one to ten names" {
    const names = [_]S{ "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k" };
    try checkBatch(names[0..10]);
    try checkBatch(names[0..1]);
    try std.testing.expectError(error.InvalidParameterCount, checkBatch(&names));
    try std.testing.expectError(error.InvalidParameterCount, checkBatch(&.{}));
    try std.testing.expectError(error.InvalidParameterName, checkBatch(&.{ "ok", "" }));
}

test "SSM history binds positive versions to requested name" {
    var row = Revision{ .Name = "/flag", .Version = 1, .LastModifiedDate = 12.5 };
    try verifyRevision("/flag", row);
    try std.testing.expectError(error.InvalidParameter, verifyRevision("/other", row));
    row.Version = 0;
    try std.testing.expectError(error.InvalidVersion, verifyRevision("/flag", row));
}
