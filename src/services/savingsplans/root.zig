const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const A = std.mem.Allocator;
const S = []const u8;

pub const Plan = struct { savingsPlanId: S, offeringId: ?S = null, state: S, end: ?S = null };
pub const Offering = struct { offeringId: S, planType: S, paymentOption: S, durationSeconds: u64, currency: ?S = null };
pub const Plans = struct { savingsPlans: []const Plan = &.{}, nextToken: ?S = null };
pub const Offerings = struct { searchResults: []const Offering = &.{}, nextToken: ?S = null };
pub const Options = struct { maxResults: u16 = 100, nextToken: ?S = null };
fn page(c: *Client, a: A, comptime op: @import("../../core/client.zig").Operation, options: Options, comptime T: type) !T {
    if (options.maxResults == 0 or options.maxResults > 1000) return error.InvalidPageSize;
    var result = try c.jsonAt(a, op, "/" ++ @tagName(op), options, T);
    result.nextToken = try checkToken(options.nextToken, result.nextToken);
    return result;
}
fn checkToken(previous: ?S, next: ?S) !?S {
    const token = next orelse return null;
    // AWS Emulator uses an empty string on the last offerings page.
    if (token.len == 0) return null;
    if (std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
    return token;
}
pub fn describeSavingsPlans(c: *Client, a: A, options: Options) !Plans {
    return page(c, a, .DescribeSavingsPlans, options, Plans);
}
pub fn describeSavingsPlansOfferings(c: *Client, a: A, options: Options) !Offerings {
    return page(c, a, .DescribeSavingsPlansOfferings, options, Offerings);
}
test "Savings Plans rejects repeated tokens and normalizes empty final tokens" {
    try std.testing.expectEqualStrings("b", (try checkToken("a", "b")).?);
    try std.testing.expect((try checkToken("a", null)) == null);
    try std.testing.expect((try checkToken("a", "")) == null);
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", "a"));
}
