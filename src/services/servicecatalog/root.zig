//! Create, describe, list and delete Service Catalog portfolios.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

/// Reuse the same token only for retries of the same creation request.
pub const CreateOptions = struct { DisplayName: S, ProviderName: S, Description: ?S = null, IdempotencyToken: S };
pub const Portfolio = struct { Id: S, ARN: S, DisplayName: S, ProviderName: S, Description: ?S = null, CreatedTime: ?f64 = null };
const Response = struct { PortfolioDetail: Portfolio };
pub const ListOptions = struct { PageSize: ?u32 = null, PageToken: ?S = null };
pub const Page = struct { PortfolioDetails: []const Portfolio, NextPageToken: ?S = null };
fn validateToken(token: S) !void {
    if (token.len == 0 or token.len > 128 or !std.ascii.isAlphanumeric(token[0])) return error.InvalidIdempotencyToken;
    for (token[1..]) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidIdempotencyToken;
}
test "Service Catalog token validates initial character and size" {
    const token: [129]u8 = @splat('z');
    try validateToken(token[0..128]);
    try validateToken("1_a-b");
    for ([_]S{ "", "-abc", "a.b", "_abc", &token }) |bad| try std.testing.expectError(error.InvalidIdempotencyToken, validateToken(bad));
}

pub fn createPortfolio(c: *Client, a: A, input: CreateOptions) !Portfolio {
    try validateToken(input.IdempotencyToken);
    const r = try c.json(a, .CreatePortfolio, input, Response);
    return r.PortfolioDetail;
}

pub fn describePortfolio(c: *Client, a: A, id: S) !Portfolio {
    const r = try c.json(a, .DescribePortfolio, .{ .Id = id }, Response);
    return r.PortfolioDetail;
}

pub fn listPortfolios(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListPortfolios, options, Page);
}

pub fn deletePortfolio(c: *Client, a: A, id: S) !void {
    return c.json(a, .DeletePortfolio, .{ .Id = id }, void);
}
