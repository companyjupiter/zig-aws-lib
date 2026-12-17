//! AWS Resource Groups inventory.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Options = struct { MaxResults: u32 = 50, NextToken: ?S = null };
pub const Groups = struct { GroupIdentifiers: []const struct { GroupName: S, GroupArn: S } = &.{}, NextToken: ?S = null };
pub const Group = struct { Name: S, GroupArn: S, Description: ?S = null };
pub const Resources = struct { Resources: []const struct { Identifier: struct { ResourceArn: S, ResourceType: S } } = &.{}, NextToken: ?S = null, QueryErrors: []const struct { ErrorCode: S, Message: ?S = null } = &.{} };
fn validate(options: Options) !void {
    if (options.MaxResults == 0 or options.MaxResults > 50) return error.InvalidPageSize;
}
fn progress(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn listGroups(c: *Client, a: A, options: Options) !Groups {
    try validate(options);
    const page = try c.jsonAt(a, .ResourceListGroups, "/groups-list", options, Groups);
    try progress(options.NextToken, page.NextToken);
    return page;
}
pub fn getGroup(c: *Client, a: A, id: S) !Group {
    return (try c.jsonAt(a, .ResourceGetGroup, "/get-group", .{ .Group = id }, struct { Group: Group })).Group;
}
pub fn listGroupResources(c: *Client, a: A, id: S, options: Options) !Resources {
    try validate(options);
    const page = try c.jsonAt(a, .ListGroupResources, "/list-group-resources", .{ .Group = id, .MaxResults = options.MaxResults, .NextToken = options.NextToken }, Resources);
    try progress(options.NextToken, page.NextToken);
    return page;
}
test "Resource Groups page size accepts one through fifty" {
    try validate(.{ .MaxResults = 1 });
    try validate(.{});
    try std.testing.expectError(error.InvalidPageSize, validate(.{ .MaxResults = 51 }));
    try std.testing.expectError(error.InvalidPageSize, validate(.{ .MaxResults = 0 }));
}
test "Resource Groups pagination requires progress" {
    try progress("a", "b");
    try std.testing.expectError(error.InvalidNextToken, progress("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, progress("a", ""));
}
