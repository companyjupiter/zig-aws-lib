//! AWS Account Management for the current commercial AWS account.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Information = struct { AccountId: S, AccountName: S, AccountState: ?S = null };
pub const Region = struct { RegionName: S, RegionOptStatus: S };
pub const Page = struct { Regions: []const Region = &.{}, NextToken: ?S = null };
pub const Options = struct { MaxResults: u8 = 50, NextToken: ?S = null };
pub fn getAccountInformation(c: *Client, a: A) !Information {
    return c.jsonAt(a, .GetAccountInformation, "/getAccountInformation", struct {}{}, Information);
}
pub fn getRegionOptStatus(c: *Client, a: A, name: S) !Region {
    if (name.len == 0 or name.len > 50) return error.InvalidRegionName;
    const result = try c.jsonAt(a, .GetRegionOptStatus, "/getRegionOptStatus", .{ .RegionName = name }, Region);
    if (!std.mem.eql(u8, result.RegionName, name)) return error.UnexpectedRegion;
    return result;
}
fn checkLimit(size: u8) !void {
    if (size == 0 or size > 50) return error.InvalidPageSize;
}
pub fn listRegions(c: *Client, a: A, options: Options) !Page {
    try checkLimit(options.MaxResults);
    const page = try c.jsonAt(a, .ListRegions, "/listRegions", options, Page);
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, options.NextToken orelse "")) return error.InvalidNextToken;
    return page;
}
test "Account region pages allow one through fifty" {
    try checkLimit(1);
    try checkLimit(50);
    try std.testing.expectError(error.InvalidPageSize, checkLimit(0));
    try std.testing.expectError(error.InvalidPageSize, checkLimit(51));
}
