//! IoT Core device inventory.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Thing = struct { thingName: S, thingArn: S, thingId: ?S = null, version: u64 };
pub const Things = struct { things: []const Thing = &.{}, nextToken: ?S = null };
pub const Principals = struct { principals: []const S = &.{}, nextToken: ?S = null };
fn thingPath(a: A, name: S, suffix: S) !S {
    if (name.len == 0 or name.len > 128) return error.InvalidThingName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_:-", ch) == null) return error.InvalidThingName;
    return std.mem.concat(a, u8, &.{ "/things/", try sig.escape(a, name, false), suffix });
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
    if (page.nextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, token orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn listThings(c: *api.Client, a: A, token: ?S) !Things {
    return list(c, a, .ListThings, Things, "/things", token);
}
pub fn describeThing(c: *api.Client, a: A, name: S) !Thing {
    return read(c, a, .DescribeThing, Thing, try thingPath(a, name, ""), "");
}
pub fn listThingPrincipals(c: *api.Client, a: A, name: S, token: ?S) !Principals {
    return list(c, a, .ListThingPrincipals, Principals, try thingPath(a, name, "/principals"), token);
}
test "IoT device paths encode colons and reject slashes" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/things/a%3Ab/principals", try thingPath(a, "a:b", "/principals"));
    try std.testing.expectError(error.InvalidThingName, thingPath(a, "a/b", ""));
}
test "IoT pagination escapes tokens" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings("nextToken=a%2Fb", try pageQuery(arena.allocator(), "a/b"));
}
