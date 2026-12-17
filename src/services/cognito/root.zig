//! Amazon Cognito user pool management.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Pool = struct { Id: S, Name: S, Arn: ?S = null };
const Response = struct { UserPool: Pool };
pub const ListOptions = struct { MaxResults: u32 = 60, NextToken: ?S = null };
pub const Page = struct { UserPools: []const Pool = &.{}, NextToken: ?S = null };
pub fn createUserPool(c: *Client, a: A, name: S) !Pool {
    const response = try c.json(a, .CreateUserPool, .{ .PoolName = name }, Response);
    return response.UserPool;
}
pub fn describeUserPool(c: *Client, a: A, id: S) !Pool {
    const response = try c.json(a, .DescribeUserPool, .{ .UserPoolId = id }, Response);
    return response.UserPool;
}
fn checkLimit(limit: u32) !void {
    if (limit == 0 or limit > 60) return error.InvalidLimit;
}
pub fn listUserPools(c: *Client, a: A, options: ListOptions) !Page {
    try checkLimit(options.MaxResults);
    return c.json(a, .ListUserPools, options, Page);
}
pub fn deleteUserPool(c: *Client, a: A, id: S) !void {
    return c.json(a, .DeleteUserPool, .{ .UserPoolId = id }, void);
}
test "Cognito page limits include both endpoints" {
    try checkLimit(1);
    try checkLimit(60);
    try std.testing.expectError(error.InvalidLimit, checkLimit(0));
    try std.testing.expectError(error.InvalidLimit, checkLimit(61));
}
