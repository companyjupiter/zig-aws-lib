//! Lambda invocation, metadata and tags. Project only metadata, excluding environment variables.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;

const mappings_path = "/2015-03-31/event-source-mappings";
pub const Mapping = struct { UUID: S, FunctionArn: S, EventSourceArn: ?S = null, State: S, BatchSize: ?u32 = null, MaximumBatchingWindowInSeconds: ?u32 = null, LastProcessingResult: ?S = null };
pub const Mappings = struct { EventSourceMappings: []const Mapping = &.{}, NextMarker: ?S = null };
fn mappingPath(a: Allocator, id: S) !S {
    if (id.len != 36) return error.InvalidMappingId;
    for (id) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-') return error.InvalidMappingId;
    return std.mem.concat(a, u8, &.{ mappings_path ++ "/", id });
}
pub fn listEventSourceMappings(c: *api.Client, a: Allocator, function: ?S, options: Options) !Mappings {
    const page = try pageQuery(a, options);
    const query = if (function) |name| try std.fmt.allocPrint(a, "FunctionName={s}&{s}", .{ try sig.escape(a, name, false), page }) else page;
    const result = try read(c, a, .ListEventSourceMappings, mappings_path, query, Mappings);
    try checkMarker(options.Marker, result.NextMarker);
    return result;
}
pub fn getEventSourceMapping(c: *api.Client, a: Allocator, id: S) !Mapping {
    return read(c, a, .GetEventSourceMapping, try mappingPath(a, id), "", Mapping);
}
pub const Configuration = struct {
    FunctionName: S,
    FunctionArn: S,
    Runtime: ?S = null,
    MemorySize: ?u32 = null,
    Timeout: ?u32 = null,
    State: ?S = null,
    Version: ?S = null,
};

pub const Page = struct { Functions: []const Configuration = &.{}, NextMarker: ?S = null };
pub const Options = struct { Marker: ?S = null, MaxItems: u16 = 50 };

pub const Alias = struct { AliasArn: S, Name: S, FunctionVersion: S };
pub const Aliases = struct { Aliases: []const Alias = &.{}, NextMarker: ?S = null };
pub const Versions = struct { Versions: []const Configuration = &.{}, NextMarker: ?S = null };
pub const AliasOptions = struct { FunctionVersion: ?S = null, Marker: ?S = null, MaxItems: u16 = 50 };

fn pageQuery(a: Allocator, options: Options) !S {
    if (options.MaxItems < 1 or options.MaxItems > 10000) return error.InvalidPageSize;
    return if (options.Marker) |marker|
        try std.fmt.allocPrint(a, "Marker={s}&MaxItems={d}", .{ try sig.escape(a, marker, false), options.MaxItems })
    else
        try std.fmt.allocPrint(a, "MaxItems={d}", .{options.MaxItems});
}

fn functionPath(a: Allocator, name: S, comptime suffix: S) !S {
    if (name.len == 0 or name.len > 256 or std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return error.InvalidFunctionName;
    return std.fmt.allocPrint(a, "/2015-03-31/functions/{s}/" ++ suffix, .{try sig.escape(a, name, false)});
}
fn read(c: *api.Client, a: Allocator, comptime op: api.Operation, path: S, query: S, comptime T: type) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
fn checkMarker(current: ?S, next: ?S) !void {
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, current orelse "")) return error.InvalidNextToken;
}

pub const Tag = struct { key: S, value: S };
pub const Tags = std.json.ArrayHashMap(S);
fn tagPath(a: Allocator, arn: S) !S {
    if (!std.mem.startsWith(u8, arn, "arn:")) return error.InvalidResourceArn;
    return std.mem.concat(a, u8, &.{ "/2017-03-31/tags/", try sig.escape(a, arn, false) });
}
fn tagLess(_: void, left: S, right: S) bool {
    return std.mem.lessThan(u8, left, right);
}
fn tagQuery(a: Allocator, keys: []const S) !S {
    if (keys.len == 0) return error.EmptyTags;
    const parts = try a.alloc(S, keys.len);
    for (keys, 0..) |key, i| {
        if (key.len == 0) return error.EmptyTagKey;
        parts[i] = try std.mem.concat(a, u8, &.{ "tagKeys=", try sig.escape(a, key, false) });
    }
    std.mem.sort(S, parts, {}, tagLess);
    return std.mem.join(a, "&", parts);
}
pub fn listTags(c: *api.Client, a: Allocator, arn: S) !Tags {
    return (try read(c, a, .ListTags, try tagPath(a, arn), "", struct { Tags: Tags = .{} })).Tags;
}
pub fn tagResource(c: *api.Client, a: Allocator, arn: S, tags: []const Tag) !void {
    if (tags.len == 0) return error.EmptyTags;
    var values = Tags{};
    defer values.deinit(a);
    for (tags) |tag| {
        if (tag.key.len == 0) return error.EmptyTagKey;
        if (values.map.contains(tag.key)) return error.DuplicateTagKey;
        try values.map.put(a, tag.key, tag.value);
    }
    return c.jsonAt(a, .TagResource, try tagPath(a, arn), .{ .Tags = values }, void);
}
pub fn untagResource(c: *api.Client, a: Allocator, arn: S, keys: []const S) !void {
    const op = api.Operation.UntagResource;
    _ = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = try tagPath(a, arn), .query = try tagQuery(a, keys) });
}

pub fn listFunctions(c: *api.Client, a: Allocator, options: Options) !Page {
    const page = try read(c, a, .ListFunctions, "/2015-03-31/functions/", try pageQuery(a, options), Page);
    try checkMarker(options.Marker, page.NextMarker);
    return page;
}
pub fn getFunctionConfiguration(c: *api.Client, a: Allocator, name: S) !Configuration {
    return read(c, a, .GetFunctionConfiguration, try functionPath(a, name, "configuration"), "", Configuration);
}

pub fn listVersionsByFunction(c: *api.Client, a: Allocator, name: S, options: Options) !Versions {
    const page = try read(c, a, .ListVersionsByFunction, try functionPath(a, name, "versions"), try pageQuery(a, options), Versions);
    try checkMarker(options.Marker, page.NextMarker);
    return page;
}
fn aliasQuery(a: Allocator, options: AliasOptions) !S {
    const query = try pageQuery(a, .{ .MaxItems = options.MaxItems, .Marker = options.Marker });
    if (options.FunctionVersion) |version| return std.fmt.allocPrint(a, "FunctionVersion={s}&{s}", .{ try sig.escape(a, version, false), query });
    return query;
}
pub fn listAliases(c: *api.Client, a: Allocator, name: S, options: AliasOptions) !Aliases {
    const page = try read(c, a, .ListAliases, try functionPath(a, name, "aliases"), try aliasQuery(a, options), Aliases);
    try checkMarker(options.Marker, page.NextMarker);
    return page;
}
fn validateAlias(alias: S) !void {
    if (alias.len == 0 or alias.len > 128) return error.InvalidAlias;
    var digits = true;
    for (alias) |ch| {
        if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidAlias;
        if (!std.ascii.isDigit(ch)) digits = false;
    }
    if (digits) return error.InvalidAlias;
}
pub fn getAlias(c: *api.Client, a: Allocator, name: S, alias: S) !Alias {
    try validateAlias(alias);
    const path = try std.fmt.allocPrint(a, "{s}/{s}", .{ try functionPath(a, name, "aliases"), alias });
    return read(c, a, .GetAlias, path, "", Alias);
}

/// `Tail` returns the end of the execution log. Lambda ignores it for `Event`.
pub const InvokeOptions = struct {
    Qualifier: ?S = null,
    InvocationType: enum { RequestResponse, Event, DryRun } = .RequestResponse,
    LogType: enum { None, Tail } = .None,
};
pub const Invocation = struct {
    /// 200 for RequestResponse, 202 for Event and 204 for DryRun.
    StatusCode: u16,
    /// Set when the function itself failed. Payload then describes the error.
    FunctionError: ?S,
    ExecutedVersion: ?S,
    /// Up to the last 4 KB of the log, base64-encoded.
    LogResult: ?S,
    /// Unparsed response bytes. Empty for Event and DryRun.
    Payload: S,
};
fn invokeQuery(a: Allocator, options: InvokeOptions) !S {
    const qualifier = options.Qualifier orelse return "";
    if (qualifier.len == 0 or qualifier.len > 128) return error.InvalidQualifier;
    return std.mem.concat(a, u8, &.{ "Qualifier=", try sig.escape(a, qualifier, false) });
}
/// Runs a function by name or ARN with a JSON payload, and sends the request once.
/// A function that fails still returns normally, so check `FunctionError`.
/// Raise `timeout_policy.attempt_ms` on a `client.share()` above the function's timeout:
/// the default is 30 seconds, and a function can keep running after `error.AwsTimeout`.
pub fn invoke(c: *api.Client, a: Allocator, name: S, payload: S, options: InvokeOptions) !Invocation {
    const op = api.Operation.Invoke;
    const reply = try c.request(a, op, .{
        .host = try op.host(a, c.region),
        .path = try functionPath(a, name, "invocations"),
        .query = try invokeQuery(a, options),
        .body = payload,
        .extra = &.{
            .{ .name = "x-amz-invocation-type", .value = @tagName(options.InvocationType) },
            .{ .name = "x-amz-log-type", .value = @tagName(options.LogType) },
        },
    });
    return .{ .StatusCode = reply.status, .FunctionError = reply.function_error, .ExecutedVersion = reply.executed_version, .LogResult = reply.log_result, .Payload = reply.body };
}

test "Lambda invocations are never repeated" {
    try std.testing.expectEqual(1, api.Operation.Invoke.attempts());
}
test "Lambda qualifiers are escaped and limited" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const long: [129]u8 = @splat('a');
    try std.testing.expectEqualStrings("", try invokeQuery(a, .{}));
    try std.testing.expectEqualStrings("Qualifier=%24LATEST", try invokeQuery(a, .{ .Qualifier = "$LATEST" }));
    _ = try invokeQuery(a, .{ .Qualifier = long[0..128] });
    for ([_]S{ "", &long }) |bad| try std.testing.expectError(error.InvalidQualifier, invokeQuery(a, .{ .Qualifier = bad }));
}

test "Lambda aliases exclude numeric versions and path separators" {
    const long: [129]u8 = @splat('a');
    try validateAlias(long[0..128]);
    try validateAlias("test_v1-2");
    for ([_]S{ "", "123", "../prod", "a/b", &long }) |bad| try std.testing.expectError(error.InvalidAlias, validateAlias(bad));
}
test "Lambda alias pagination signs sorted and escaped parameters" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const query = try aliasQuery(arena.allocator(), .{ .FunctionVersion = "1", .Marker = "a+/=", .MaxItems = 5 });
    try std.testing.expectEqualStrings("FunctionVersion=1&Marker=a%2B%2F%3D&MaxItems=5", query);
    try std.testing.expectError(error.InvalidNextToken, checkMarker("same", "same"));
}

test "Lambda metadata validates limits before transport" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var c = try api.Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer c.deinit();
    try std.testing.expectError(error.InvalidPageSize, listFunctions(&c, a, .{ .MaxItems = 10001 }));
    try std.testing.expectError(error.MissingCredentials, listFunctions(&c, a, .{ .MaxItems = 10000, .Marker = "a+/=" }));
    try std.testing.expectError(error.InvalidFunctionName, getFunctionConfiguration(&c, a, ".."));
    try std.testing.expectError(error.MissingCredentials, getFunctionConfiguration(&c, a, "demo"));
}

test "Lambda tag queries sort encoded keys" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("tagKeys=a%2Fb&tagKeys=z%20x", try tagQuery(a, &.{ "z x", "a/b" }));
    try std.testing.expectError(error.EmptyTags, tagQuery(a, &.{}));
}

test "Lambda mapping paths reject invalid identifiers" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const id = "12345678-1234-1234-1234-123456789abc";
    try std.testing.expectEqualStrings("/2015-03-31/event-source-mappings/" ++ id, try mappingPath(a, id));
    try std.testing.expectError(error.InvalidMappingId, mappingPath(a, "12345678/1234-1234-1234-123456789abc"));
    try std.testing.expectError(error.InvalidMappingId, mappingPath(a, "short"));
}
