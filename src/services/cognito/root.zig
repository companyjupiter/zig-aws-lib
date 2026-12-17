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
    const page = try c.json(a, .ListUserPools, options, Page);
    try progress(options.NextToken, page.NextToken);
    return page;
}
pub const AppSummary = struct { ClientId: S, ClientName: S, UserPoolId: S };
pub const Apps = struct { UserPoolClients: []const AppSummary = &.{}, NextToken: ?S = null };
/// Intentionally omit ClientSecret from the decoded result.
pub const AppSettings = struct { ClientId: S, ClientName: S, UserPoolId: S, EnableTokenRevocation: ?bool = null, AllowedOAuthFlowsUserPoolClient: ?bool = null, SupportedIdentityProviders: []const S = &.{} };
fn progress(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn listUserPoolClients(c: *Client, a: A, pool: S, options: ListOptions) !Apps {
    try checkLimit(options.MaxResults);
    const page = try c.json(a, .ListUserPoolClients, .{ .UserPoolId = pool, .MaxResults = options.MaxResults, .NextToken = options.NextToken }, Apps);
    try progress(options.NextToken, page.NextToken);
    return page;
}
pub fn describeUserPoolClient(c: *Client, a: A, pool: S, id: S) !AppSettings {
    return (try c.json(a, .DescribeUserPoolClient, .{ .UserPoolId = pool, .ClientId = id }, struct { UserPoolClient: AppSettings })).UserPoolClient;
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

test "Cognito app client cursors must advance" {
    try progress("a", "b");
    try std.testing.expectError(error.InvalidNextToken, progress("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, progress("a", ""));
}
