const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Hub = struct { HubArn: S, AutoEnableControls: ?bool = null, ControlFindingGenerator: ?S = null };
pub const Standard = struct { StandardsArn: S, Name: S };
pub const Subscription = struct { StandardsArn: S, StandardsSubscriptionArn: S, StandardsStatus: S };
pub const Catalog = struct { Standards: []const Standard = &.{}, NextToken: ?S = null };
pub const Enabled = struct { StandardsSubscriptions: []const Subscription = &.{}, NextToken: ?S = null };
pub const Options = struct { MaxResults: u8 = 100, NextToken: ?S = null };
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
fn checkSize(size: u8) !void {
    if (size == 0 or size > 100) return error.InvalidPageSize;
}
fn checkToken(previous: ?S, next: ?S) !void {
    if (next) |pos| if (pos.len == 0 or std.mem.eql(u8, pos, previous orelse "")) return error.InvalidNextToken;
}
pub fn describeHub(c: *api.Client, a: A) !Hub {
    return read(c, a, .DescribeHub, Hub, "/accounts", "");
}
pub fn describeStandards(c: *api.Client, a: A, options: Options) !Catalog {
    try checkSize(options.MaxResults);
    const query = if (options.NextToken) |pos| try std.fmt.allocPrint(a, "MaxResults={d}&NextToken={s}", .{ options.MaxResults, try sig.escape(a, pos, false) }) else try std.fmt.allocPrint(a, "MaxResults={d}", .{options.MaxResults});
    const page = try read(c, a, .DescribeStandards, Catalog, "/standards", query);
    try checkToken(options.NextToken, page.NextToken);
    return page;
}
pub fn getEnabledStandards(c: *api.Client, a: A, options: Options) !Enabled {
    try checkSize(options.MaxResults);
    const page = try c.jsonAt(a, .GetEnabledStandards, "/standards/get", options, Enabled);
    try checkToken(options.NextToken, page.NextToken);
    return page;
}
test "Security Hub page sizes include one through one hundred" {
    try checkSize(1);
    try checkSize(100);
    try std.testing.expectError(error.InvalidPageSize, checkSize(0));
    try std.testing.expectError(error.InvalidPageSize, checkSize(101));
}
test "Security Hub rejects stalled standard pages" {
    try checkToken("a", "b");
    try checkToken("a", null);
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", ""));
}
