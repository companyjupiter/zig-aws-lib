//! Inspect directory inventory, account limits and log subscriptions.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const DirectoryOptions = struct { DirectoryIds: ?[]const S = null, NextToken: ?S = null, Limit: ?u32 = null };
pub const Directory = struct { DirectoryId: S, Name: S, Stage: ?S = null, Type: ?S = null };
pub const Directories = struct { DirectoryDescriptions: []const Directory = &.{}, NextToken: ?S = null };
pub const Limits = struct {
    CloudOnlyDirectoriesLimit: u32,
    CloudOnlyDirectoriesCurrentCount: u32,
    CloudOnlyDirectoriesLimitReached: bool,
    CloudOnlyMicrosoftADLimit: u32,
    CloudOnlyMicrosoftADCurrentCount: u32,
    CloudOnlyMicrosoftADLimitReached: bool,
    ConnectedDirectoriesLimit: u32,
    ConnectedDirectoriesCurrentCount: u32,
    ConnectedDirectoriesLimitReached: bool,
};
pub const LogOptions = struct { DirectoryId: ?S = null, NextToken: ?S = null, Limit: ?u32 = null };
pub const Subscription = struct { DirectoryId: S, LogGroupName: S };
pub const Subscriptions = struct { LogSubscriptions: []const Subscription = &.{}, NextToken: ?S = null };
fn validateId(id: S) !void {
    if (id.len != 12 or !std.mem.startsWith(u8, id, "d-")) return error.InvalidDirectoryId;
    for (id[2..]) |ch| if (!std.ascii.isDigit(ch) and !(ch >= 'a' and ch <= 'f')) return error.InvalidDirectoryId;
}
fn checkToken(current: ?S, next: ?S) !void {
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, current orelse "")) return error.InvalidNextToken;
}
test "Directory Service identifiers require ten lowercase hex digits" {
    try validateId("d-012345abcd");
    for ([_]S{ "d-012345abc", "d-012345abcde", "x-012345abcd", "d-012345abcD", "d-012345abcg" }) |bad| try std.testing.expectError(error.InvalidDirectoryId, validateId(bad));
}
test "Directory Service cursors must advance" {
    try checkToken(null, null);
    try checkToken("a", "b");
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", ""));
}

pub fn describeDirectories(c: *Client, a: A, options: DirectoryOptions) !Directories {
    if (options.DirectoryIds) |ids| for (ids) |id| try validateId(id);
    const page = try c.json(a, .DescribeDirectories, options, Directories);
    try checkToken(options.NextToken, page.NextToken);
    return page;
}

pub fn getDirectoryLimits(
    c: *Client,
    a: A,
) !Limits {
    const result = try c.json(a, .GetDirectoryLimits, struct {}{}, struct { DirectoryLimits: Limits });
    return result.DirectoryLimits;
}

pub fn listLogSubscriptions(c: *Client, a: A, options: LogOptions) !Subscriptions {
    if (options.DirectoryId) |id| try validateId(id);
    const page = try c.json(a, .ListLogSubscriptions, options, Subscriptions);
    try checkToken(options.NextToken, page.NextToken);
    return page;
}
