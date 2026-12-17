//! AWS X-Ray group settings and sampling rules.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Group = struct { GroupName: S, GroupARN: S, FilterExpression: ?S = null, InsightsConfiguration: ?struct { InsightsEnabled: ?bool = null, NotificationsEnabled: ?bool = null } = null };
pub const Groups = struct { Groups: []const Group = &.{}, NextToken: ?S = null };
pub const Rules = struct { SamplingRuleRecords: []const struct { SamplingRule: struct { RuleName: ?S = null, Priority: u32, FixedRate: f64, ReservoirSize: u32 } } = &.{}, NextToken: ?S = null };

fn validateName(name: S) !void {
    const count = try std.unicode.utf8CountCodepoints(name);
    if (count == 0 or count > 32) return error.InvalidGroupName;
}
fn checkToken(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn getGroups(c: *Client, a: A, token: ?S) !Groups {
    const page = try c.jsonAt(a, .GetGroups, "/Groups", .{ .NextToken = token }, Groups);
    try checkToken(token, page.NextToken);
    return page;
}
pub fn getGroup(c: *Client, a: A, name: S) !Group {
    try validateName(name);
    return (try c.jsonAt(a, .GetGroup, "/GetGroup", .{ .GroupName = name }, struct { Group: Group })).Group;
}
pub fn getSamplingRules(c: *Client, a: A, token: ?S) !Rules {
    const page = try c.jsonAt(a, .GetSamplingRules, "/GetSamplingRules", .{ .NextToken = token }, Rules);
    try checkToken(token, page.NextToken);
    return page;
}
test "X-Ray group names allow 32 characters" {
    const name: [33]u8 = @splat('a');
    try validateName(name[0..32]);
    try std.testing.expectError(error.InvalidGroupName, validateName(&name));
    try std.testing.expectError(error.InvalidGroupName, validateName(""));
}
test "X-Ray cursors must advance" {
    try checkToken(null, null);
    try checkToken("a", "b");
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", ""));
}
