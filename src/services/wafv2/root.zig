//! Manage WAF v2 IP sets with optimistic locking.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Scope = enum { REGIONAL, CLOUDFRONT };
pub const CreateOptions = struct { Name: S, Scope: Scope = .REGIONAL, IPAddressVersion: enum { IPV4, IPV6 } = .IPV4, Addresses: []const S, Description: ?S = null };
pub const Key = struct { Name: S, Scope: Scope = .REGIONAL, Id: S };
pub const UpdateOptions = struct { Name: S, Scope: Scope = .REGIONAL, Id: S, LockToken: S, Addresses: []const S, Description: ?S = null };
pub const DeleteOptions = struct { Name: S, Scope: Scope = .REGIONAL, Id: S, LockToken: S };
pub const Summary = struct { Name: S, Id: S, ARN: S, Description: ?S = null, LockToken: ?S = null };
pub const Read = struct { IPSet: struct { Name: S, Id: S, ARN: S, Description: ?S = null, IPAddressVersion: S, Addresses: []const S }, LockToken: S };
pub const ListOptions = struct { Scope: Scope = .REGIONAL, Limit: ?u32 = null, NextMarker: ?S = null };
pub const Page = struct { IPSets: []const Summary, NextMarker: ?S = null };
fn validateToken(token: S) !void {
    if (token.len != 36) return error.InvalidLockToken;
    for (token, 0..) |ch, i| {
        const separator = i == 8 or i == 13 or i == 18 or i == 23;
        if (separator) {
            if (ch != '-') return error.InvalidLockToken;
        } else if (!std.ascii.isDigit(ch) and (ch < 'a' or ch > 'f')) return error.InvalidLockToken;
    }
}
test "WAF lock token accepts lowercase UUIDs and rejects malformed values" {
    try validateToken("12345678-abcd-1234-abcd-123456789abc");
    for ([_]S{ "", "12345678-abcd-1234-abcd-123456789ab", "12345678_abcd-1234-abcd-123456789abc", "12345678-abcd-1234-abcd-123456789abG" }) |bad| try std.testing.expectError(error.InvalidLockToken, validateToken(bad));
}

pub fn createIPSet(c: *Client, a: A, input: CreateOptions) !Summary {
    const r = try c.json(a, .CreateIPSet, input, struct { Summary: Summary });
    return r.Summary;
}

pub fn getIPSet(c: *Client, a: A, key: Key) !Read {
    return c.json(a, .GetIPSet, key, Read);
}

pub fn listIPSets(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListIPSets, options, Page);
}

pub fn updateIPSet(c: *Client, a: A, input: UpdateOptions) !S {
    try validateToken(input.LockToken);
    const r = try c.json(a, .UpdateIPSet, input, struct { NextLockToken: S });
    return r.NextLockToken;
}

pub fn deleteIPSet(c: *Client, a: A, input: DeleteOptions) !void {
    try validateToken(input.LockToken);
    return c.json(a, .DeleteIPSet, input, void);
}
