//! API Gateway v2 metadata for HTTP and WebSocket APIs.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
const base = "/v2/apis";
pub const Integration = struct {
    integrationId: S,
    integrationType: S,
    integrationMethod: ?S = null,
    integrationUri: ?S = null,
    connectionType: ?S = null,
    payloadFormatVersion: ?S = null,
    timeoutInMillis: ?u32 = null,
};
fn integrationPath(a: A, id: S, integration_id: S) !S {
    if (integration_id.len == 0) return error.InvalidIntegrationId;
    for (integration_id) |ch| if (!std.ascii.isAlphanumeric(ch)) return error.InvalidIntegrationId;
    return std.mem.concat(a, u8, &.{ try resourcePath(a, id, "/integrations/"), integration_id });
}
pub fn getIntegrations(c: *api.Client, a: A, id: S, options: Options) !Page(Integration) {
    return list(c, a, .GetIntegrations, Integration, try resourcePath(a, id, "/integrations"), options);
}
pub fn getIntegration(c: *api.Client, a: A, id: S, integration_id: S) !Integration {
    return read(c, a, .GetIntegration, Integration, try integrationPath(a, id, integration_id), "");
}
pub const Api = struct { apiId: S, name: S, protocolType: S, apiEndpoint: ?S = null, version: ?S = null };
pub const Route = struct { routeKey: S, routeId: ?S = null, target: ?S = null, authorizationType: ?S = null };
pub const Stage = struct { stageName: S, deploymentId: ?S = null, autoDeploy: ?bool = null };
pub const Options = struct { maxResults: u32 = 25, nextToken: ?S = null };
pub fn Page(comptime T: type) type {
    return struct { items: []const T = &.{}, nextToken: ?S = null };
}

fn resourcePath(a: A, id: S, comptime suffix: S) !S {
    if (id.len == 0) return error.InvalidApiId;
    for (id) |ch| if (!std.ascii.isAlphanumeric(ch)) return error.InvalidApiId;
    return std.mem.concat(a, u8, &.{ base ++ "/", id, suffix });
}
fn pageQuery(a: A, options: Options) !S {
    if (options.maxResults == 0) return error.InvalidPageSize;
    if (options.nextToken) |next| return std.fmt.allocPrint(a, "maxResults={d}&nextToken={s}", .{ options.maxResults, try sig.escape(a, next, false) });
    return std.fmt.allocPrint(a, "maxResults={d}", .{options.maxResults});
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
fn list(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, options: Options) !Page(T) {
    const page = try read(c, a, op, Page(T), path, try pageQuery(a, options));
    if (page.nextToken) |token| if (token.len == 0 or std.mem.eql(u8, token, options.nextToken orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn getApis(c: *api.Client, a: A, options: Options) !Page(Api) {
    return list(c, a, .GetApis, Api, base, options);
}
pub fn getApi(c: *api.Client, a: A, id: S) !Api {
    return read(c, a, .GetApi, Api, try resourcePath(a, id, ""), "");
}
pub fn getRoutes(c: *api.Client, a: A, id: S, options: Options) !Page(Route) {
    return list(c, a, .GetRoutes, Route, try resourcePath(a, id, "/routes"), options);
}
pub fn getStages(c: *api.Client, a: A, id: S, options: Options) !Page(Stage) {
    return list(c, a, .GetStages, Stage, try resourcePath(a, id, "/stages"), options);
}

test "API Gateway IDs stay within one path segment" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/v2/apis/abc123/routes", try resourcePath(a, "abc123", "/routes"));
    for ([_]S{ "", "../other", "abc/routes", "abc?x" }) |bad| try std.testing.expectError(error.InvalidApiId, resourcePath(a, bad, ""));
}
test "API Gateway continuation tokens are encoded exactly once" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectError(error.InvalidPageSize, pageQuery(a, .{ .maxResults = 0 }));
    try std.testing.expectEqualStrings("maxResults=5&nextToken=a%2B%2F%3D", try pageQuery(a, .{ .maxResults = 5, .nextToken = "a+/=" }));
}

test "API Gateway integration paths validate both IDs" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/v2/apis/a1/integrations/b2", try integrationPath(a, "a1", "b2"));
    try std.testing.expectError(error.InvalidIntegrationId, integrationPath(a, "a1", "../b2"));
    try std.testing.expectError(error.InvalidApiId, integrationPath(a, "a/b", "b2"));
}
