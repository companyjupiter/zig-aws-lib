//! One paid GetCostAndUsage page per call. End is exclusive. Monetary amounts
//! and usage quantities remain decimal strings with their accompanying unit.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
pub const Period = struct { Start: S, End: S };
pub const GroupBy = struct { Type: enum { DIMENSION, TAG, COST_CATEGORY }, Key: S };
pub const Request = struct {
    TimePeriod: Period,
    Granularity: enum { DAILY, MONTHLY, HOURLY } = .DAILY,
    Metrics: []const S,
    Filter: ?std.json.Value = null,
    GroupBy: ?[]const GroupBy = null,
    NextPageToken: ?S = null,
};
pub const Metric = struct { Amount: S, Unit: S };
pub const MetricMap = std.json.ArrayHashMap(Metric);
pub const Group = struct { Keys: []const S, Metrics: MetricMap };
pub const Result = struct {
    TimePeriod: Period,
    Total: MetricMap = .{},
    Groups: []const Group = &.{},
    Estimated: bool = false,
};
pub const Page = struct { ResultsByTime: []const Result, NextPageToken: ?S = null };

fn date(s: S) bool {
    if (s.len != 10 or s[4] != '-' or s[7] != '-') return false;
    for (s, 0..) |ch, i| if (i != 4 and i != 7 and !std.ascii.isDigit(ch)) return false;
    const year = std.fmt.parseInt(u16, s[0..4], 10) catch return false;
    const month = std.fmt.parseInt(u8, s[5..7], 10) catch return false;
    const day = std.fmt.parseInt(u8, s[8..10], 10) catch return false;
    return year >= 1970 and month >= 1 and month <= 12 and day >= 1 and day <= std.time.epoch.getDaysInMonth(year, @fromBackingInt(@intCast(month)));
}

pub fn getCostAndUsage(c: *Client, a: std.mem.Allocator, request: Request) !Page {
    const p = request.TimePeriod;
    if (!date(p.Start) or !date(p.End) or std.mem.order(u8, p.Start, p.End) != .lt) return error.InvalidPeriod;
    if (request.Metrics.len == 0) return error.MissingMetrics;
    if (request.GroupBy) |g| if (g.len > 2) return error.TooManyGroups;
    const page = try c.json(a, .GetCostAndUsage, request, Page);
    if (page.NextPageToken) |token| if (std.mem.eql(u8, token, request.NextPageToken orelse "")) return error.InvalidNextToken;
    return page;
}

test "exclusive calendar bounds and decimal precision" {
    try std.testing.expect(date("2024-02-29"));
    try std.testing.expect(!date("2025-02-29"));
    try std.testing.expect(!date("2025-10-32"));
    const total = try std.json.parseFromSlice(MetricMap, std.testing.allocator,
        \\{"UnblendedCost":{"Amount":"0.000000000000000001","Unit":"USD"}}
    , .{});
    defer total.deinit();
    try std.testing.expectEqualStrings("0.000000000000000001", total.value.map.get("UnblendedCost").?.Amount);
}
