//! API Gateway REST APIs. For HTTP and WebSocket APIs use apigatewayv2.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
const base = "/restapis";
pub const RestApi = struct { id: S, name: S, description: ?S = null, version: ?S = null, rootResourceId: ?S = null, disableExecuteApiEndpoint: ?bool = null };
pub const Resource = struct { id: S, path: S, parentId: ?S = null, pathPart: ?S = null };
pub const Options = struct { limit: u16 = 25, position: ?S = null };
pub fn Page(comptime T: type) type {
    return struct { items: []const T, position: ?S };
}
fn pathFor(a: A, id: S, comptime suffix: S) !S {
    if (id.len == 0) return error.InvalidRestApiId;
    for (id) |ch| if (!std.ascii.isAlphanumeric(ch)) return error.InvalidRestApiId;
    return std.mem.concat(a, u8, &.{ base ++ "/", id, suffix });
}
fn pageQuery(a: A, options: Options) !S {
    if (options.limit == 0 or options.limit > 500) return error.InvalidPageSize;
    if (options.position) |pos| return std.fmt.allocPrint(a, "limit={d}&position={s}", .{ options.limit, try sig.escape(a, pos, false) });
    return std.fmt.allocPrint(a, "limit={d}", .{options.limit});
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query, .extra = &.{.{ .name = "accept", .value = "application/json" }} });
    return json.decode(T, a, reply.body);
}
fn list(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, options: Options) !Page(T) {
    const page = try read(c, a, op, struct { item: []const T = &.{}, position: ?S = null }, path, try pageQuery(a, options));
    if (page.position) |pos| if (pos.len == 0 or std.mem.eql(u8, pos, options.position orelse "")) return error.InvalidNextToken;
    return .{ .items = page.item, .position = page.position };
}
pub fn getRestApis(c: *api.Client, a: A, options: Options) !Page(RestApi) {
    return list(c, a, .GetRestApis, RestApi, base, options);
}
pub fn getRestApi(c: *api.Client, a: A, id: S) !RestApi {
    return read(c, a, .GetRestApi, RestApi, try pathFor(a, id, ""), "");
}
pub fn getResources(c: *api.Client, a: A, id: S, options: Options) !Page(Resource) {
    return list(c, a, .ApiGatewayGetResources, Resource, try pathFor(a, id, "/resources"), options);
}
test "REST API identifiers stay in one path segment" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/restapis/abc1/resources", try pathFor(a, "abc1", "/resources"));
    try std.testing.expectError(error.InvalidRestApiId, pathFor(a, "a/b", ""));
}
test "REST API pagination escapes opaque positions" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("limit=500&position=a%2Fb%2B", try pageQuery(a, .{ .limit = 500, .position = "a/b+" }));
    try std.testing.expectError(error.InvalidPageSize, pageQuery(a, .{ .limit = 501 }));
}
