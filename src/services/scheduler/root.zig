//! EventBridge Scheduler inventory.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Group = struct { Name: S, Arn: S, State: S };
pub const Groups = struct { ScheduleGroups: []const Group, NextToken: ?S = null };
pub const Schedules = struct { Schedules: []const struct { Name: S, Arn: S, State: S, GroupName: S }, NextToken: ?S = null };
fn validate(name: S) !void {
    if (name.len == 0 or name.len > 64 or std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return error.InvalidGroup;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_.-", ch) == null) return error.InvalidGroup;
}
fn pageQuery(a: A, group: ?S, token: ?S) !S {
    const prefix = if (token) |next| try std.fmt.allocPrint(a, "NextToken={s}", .{try sig.escape(a, next, false)}) else "";
    if (group) |name| {
        try validate(name);
        return std.fmt.allocPrint(a, "{s}{s}ScheduleGroup={s}", .{ prefix, if (token != null) "&" else "", name });
    }
    return prefix;
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
fn list(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, group: ?S, token: ?S) !T {
    const page = try read(c, a, op, T, path, try pageQuery(a, group, token));
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, token orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn listScheduleGroups(c: *api.Client, a: A, token: ?S) !Groups {
    return list(c, a, .ListScheduleGroups, Groups, "/schedule-groups", null, token);
}
pub fn getScheduleGroup(c: *api.Client, a: A, name: S) !Group {
    try validate(name);
    return read(c, a, .GetScheduleGroup, Group, try std.mem.concat(a, u8, &.{ "/schedule-groups/", name }), "");
}
pub fn listSchedules(c: *api.Client, a: A, group: S, token: ?S) !Schedules {
    return list(c, a, .ListSchedules, Schedules, "/schedules", group, token);
}
test "Scheduler group names reject path separators" {
    try validate("test.a-b_1");
    for ([_]S{ "", "..", "a/b" }) |name| try std.testing.expectError(error.InvalidGroup, validate(name));
}
test "Scheduler tokens sort before the group filter" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings("NextToken=a%2Fb&ScheduleGroup=demo", try pageQuery(arena.allocator(), "demo", "a/b"));
}
