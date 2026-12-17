//! AWS AppConfig inventory.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Application = struct { Id: S, Name: S };
pub const Environment = struct { Id: S, Name: S, State: ?S = null };
pub const Profile = struct { Id: S, Name: S, Type: ?S = null };
pub fn Page(comptime Item: type) type {
    return struct { Items: []const Item = &.{}, NextToken: ?S = null };
}
fn appPath(a: A, id: S, suffix: S) !S {
    if (id.len < 4 or id.len > 7) return error.InvalidAppId;
    for (id) |ch| if (!std.ascii.isLower(ch) and !std.ascii.isDigit(ch)) return error.InvalidAppId;
    return std.mem.concat(a, u8, &.{ "/applications/", id, suffix });
}
fn pageQuery(a: A, token: ?S) !S {
    if (token) |next| return std.fmt.allocPrint(a, "next_token={s}", .{try sig.escape(a, next, false)});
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
pub fn listApplications(c: *api.Client, a: A, token: ?S) !Page(Application) {
    return list(c, a, .AppConfigListApplications, Page(Application), "/applications", token);
}
pub fn listEnvironments(c: *api.Client, a: A, id: S, token: ?S) !Page(Environment) {
    return list(c, a, .ListEnvironments, Page(Environment), try appPath(a, id, "/environments"), token);
}
pub fn listConfigurationProfiles(c: *api.Client, a: A, id: S, token: ?S) !Page(Profile) {
    return list(c, a, .ListConfigurationProfiles, Page(Profile), try appPath(a, id, "/configurationprofiles"), token);
}
test "AppConfig application IDs contain four to seven lowercase letters or digits" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/applications/a123/environments", try appPath(a, "a123", "/environments"));
    for ([_]S{ "abc", "12345678", "A123", "a/bc" }) |id| try std.testing.expectError(error.InvalidAppId, appPath(a, id, ""));
}
test "AppConfig uses escaped snake case pagination tokens" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings("next_token=a%2Fb", try pageQuery(arena.allocator(), "a/b"));
}
