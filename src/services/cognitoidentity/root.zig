//! Create, describe, list and delete Cognito identity pools with guest access disabled by default.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const CreateOptions = struct { IdentityPoolName: S, AllowUnauthenticatedIdentities: bool = false, AllowClassicFlow: ?bool = null };
pub const Pool = struct { IdentityPoolName: S, IdentityPoolId: S, AllowUnauthenticatedIdentities: bool, AllowClassicFlow: ?bool = null };
pub const Summary = struct { IdentityPoolName: S, IdentityPoolId: S };
pub const Page = struct { IdentityPools: []const Summary, NextToken: ?S = null };
pub const ListOptions = struct {
    MaxResults: u32 = 60,
    NextToken: ?S = null,
    fn validate(self: ListOptions) !void {
        if (self.MaxResults == 0 or self.MaxResults > 60) return error.InvalidLimit;
    }
};
test "Cognito Identity guest access requires explicit opt-in" {
    const input = CreateOptions{ .IdentityPoolName = "demo" };
    try std.testing.expect(!input.AllowUnauthenticatedIdentities);
}
test "Cognito Identity list accepts 1 to 60 pools" {
    try (ListOptions{}).validate();
    try (ListOptions{ .MaxResults = 1 }).validate();
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 0 }).validate());
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 61 }).validate());
}

pub fn createIdentityPool(c: *Client, a: A, input: CreateOptions) !Pool {
    return c.json(a, .CreateIdentityPool, input, Pool);
}

pub fn describeIdentityPool(c: *Client, a: A, id: S) !Pool {
    return c.json(a, .DescribeIdentityPool, .{ .IdentityPoolId = id }, Pool);
}

pub fn listIdentityPools(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    return c.json(a, .ListIdentityPools, options, Page);
}

pub fn deleteIdentityPool(c: *Client, a: A, id: S) !void {
    return c.json(a, .DeleteIdentityPool, .{ .IdentityPoolId = id }, void);
}
