//! EventBridge schema inventory.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const SchemaVersion = struct { SchemaVersion: S, Type: S, SchemaArn: ?S = null, SchemaName: ?S = null };
pub const Versions = struct { SchemaVersions: []const SchemaVersion = &.{}, NextToken: ?S = null };
pub const Definition = struct { SchemaName: S, SchemaVersion: S, Type: S, Content: S, Description: ?S = null, VersionCreatedDate: ?S = null, SchemaArn: ?S = null };
fn schemaPath(a: A, registry: S, name: S, suffix: S) !S {
    if (name.len == 0 or std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return error.InvalidSchemaName;
    return std.mem.concat(a, u8, &.{ try registryPath(a, registry, "/schemas/name/"), try sig.escape(a, name, false), suffix });
}
pub fn listSchemaVersions(c: *api.Client, a: A, registry: S, name: S, token: ?S) !Versions {
    return list(c, a, .ListSchemaVersions, Versions, try schemaPath(a, registry, name, "/versions"), token);
}
/// A null version requests the latest definition.
pub fn describeSchema(c: *api.Client, a: A, registry: S, name: S, version: ?S) !Definition {
    const query = if (version) |v| try std.fmt.allocPrint(a, "schemaVersion={s}", .{try sig.escape(a, v, false)}) else "";
    return read(c, a, .DescribeSchema, Definition, try schemaPath(a, registry, name, ""), query);
}
pub const Registry = struct { RegistryName: S, RegistryArn: S, Description: ?S = null };
pub const Registries = struct { Registries: []const Registry = &.{}, NextToken: ?S = null };
pub const Schemas = struct { Schemas: []const struct { SchemaName: S, SchemaArn: ?S = null, VersionCount: ?u64 = null } = &.{}, NextToken: ?S = null };
fn registryPath(a: A, name: S, suffix: S) !S {
    if (name.len == 0 or std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return error.InvalidRegistry;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_.-", ch) == null) return error.InvalidRegistry;
    return std.mem.concat(a, u8, &.{ "/v1/registries/name/", name, suffix });
}
fn pageQuery(a: A, token: ?S) !S {
    if (token) |next| return std.fmt.allocPrint(a, "nextToken={s}", .{try sig.escape(a, next, false)});
    return "";
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
fn list(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, token: ?S) !T {
    const page = try read(c, a, op, T, path, try pageQuery(a, token));
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, token orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn listRegistries(c: *api.Client, a: A, token: ?S) !Registries {
    return list(c, a, .ListRegistries, Registries, "/v1/registries", token);
}
pub fn describeRegistry(c: *api.Client, a: A, name: S) !Registry {
    return read(c, a, .DescribeRegistry, Registry, try registryPath(a, name, ""), "");
}
pub fn listSchemas(c: *api.Client, a: A, name: S, token: ?S) !Schemas {
    return list(c, a, .ListSchemas, Schemas, try registryPath(a, name, "/schemas"), token);
}
test "EventBridge registry paths keep names in one segment" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/v1/registries/name/aws.events/schemas", try registryPath(a, "aws.events", "/schemas"));
    try std.testing.expectError(error.InvalidRegistry, registryPath(a, "a/b", ""));
}
test "EventBridge schema pagination escapes tokens" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings("nextToken=a%2Fb", try pageQuery(arena.allocator(), "a/b"));
}

test "EventBridge version paths encode schema names" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/v1/registries/name/demo/schemas/name/a%2Fb/versions", try schemaPath(a, "demo", "a/b", "/versions"));
    try std.testing.expectError(error.InvalidSchemaName, schemaPath(a, "demo", "..", ""));
}
