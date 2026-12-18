const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const A = std.mem.Allocator;
const S = []const u8;

pub const Enrollment = struct { status: S, memberAccountsEnrolled: ?bool = null, numberOfMemberAccountsOptedIn: ?u32 = null };
pub const Finding = struct { name: S, value: f64 };
pub const Summary = struct { recommendationResourceType: S, accountId: ?S = null, summaries: []const Finding = &.{} };
pub const Page = struct { recommendationSummaries: []const Summary = &.{}, nextToken: ?S = null };
pub const Options = struct { maxResults: u16 = 100, nextToken: ?S = null };
pub fn getEnrollmentStatus(c: *Client, a: A) !Enrollment {
    return c.json(a, .GetEnrollmentStatus, struct {}{}, Enrollment);
}
fn checkSize(size: u16) !void {
    if (size > 1000) return error.InvalidPageSize;
}
pub fn getRecommendationSummaries(c: *Client, a: A, options: Options) !Page {
    try checkSize(options.maxResults);
    const page = try c.json(a, .GetRecommendationSummaries, options, Page);
    if (page.nextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, options.nextToken orelse "")) return error.InvalidNextToken;
    return page;
}
test "Compute Optimizer accepts up to one thousand results" {
    try checkSize(1000);
    try std.testing.expectError(error.InvalidPageSize, checkSize(1001));
}
