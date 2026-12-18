//! Regional AWS Resource Explorer inventory.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const A = std.mem.Allocator;
const S = []const u8;
pub const Index = struct { Arn: S, Region: S, Type: S };
pub const Detail = struct { Arn: S, Type: S, State: S };
pub const Indexes = struct { Indexes: []const Index = &.{}, NextToken: ?S = null };
pub const Views = struct { Views: []const S = &.{}, NextToken: ?S = null };
pub const Options = struct { MaxResults: u8 = 50, NextToken: ?S = null };
fn checkSize(size: u8, max: u8) !void {
    if (size == 0 or size > max) return error.InvalidPageSize;
}
fn checkToken(previous: ?S, next: ?S) !void {
    if (next) |pos| if (pos.len == 0 or std.mem.eql(u8, pos, previous orelse "")) return error.InvalidNextToken;
}
pub fn getIndex(c: *Client, a: A) !Detail {
    return c.jsonAt(a, .GetIndex, "/GetIndex", struct {}{}, Detail);
}
pub fn listIndexes(c: *Client, a: A, options: Options) !Indexes {
    try checkSize(options.MaxResults, 100);
    const page = try c.jsonAt(a, .ListIndexes, "/ListIndexes", options, Indexes);
    try checkToken(options.NextToken, page.NextToken);
    return page;
}
pub fn listViews(c: *Client, a: A, options: Options) !Views {
    try checkSize(options.MaxResults, 50);
    const page = try c.jsonAt(a, .ListViews, "/ListViews", options, Views);
    try checkToken(options.NextToken, page.NextToken);
    return page;
}
test "Resource Explorer page limits vary by operation" {
    try checkSize(50, 50);
    try checkSize(100, 100);
    try std.testing.expectError(error.InvalidPageSize, checkSize(51, 50));
    try std.testing.expectError(error.InvalidPageSize, checkSize(0, 100));
}
test "Resource Explorer rejects repeated tokens" {
    try checkToken("a", "b");
    try checkToken("a", null);
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", ""));
}
