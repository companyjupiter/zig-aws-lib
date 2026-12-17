//! List and describe trails and look up events with filters and pagination.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Trail = struct { Name: S, TrailARN: S, HomeRegion: ?S = null, S3BucketName: ?S = null, S3KeyPrefix: ?S = null, IsMultiRegionTrail: ?bool = null, LogFileValidationEnabled: ?bool = null };
pub const Page = struct { Trails: []const Trail, NextToken: ?S = null };
pub const DescribeOptions = struct { trailNameList: ?[]const S = null, includeShadowTrails: ?bool = null };
pub const Description = struct { trailList: []const Trail };
pub const Attribute = struct { AttributeKey: S, AttributeValue: S };
/// StartTime and EndTime are Unix timestamps in seconds.
pub const LookupOptions = struct {
    LookupAttributes: ?[]const Attribute = null,
    StartTime: ?i64 = null,
    EndTime: ?i64 = null,
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: LookupOptions) !void {
        if (self.LookupAttributes) |attrs| if (attrs.len > 1) return error.TooManyAttributes;
        if (self.MaxResults) |size| if (size == 0 or size > 50) return error.InvalidLimit;
        if (self.StartTime) |start| if (self.EndTime) |end| if (start > end) return error.InvalidTimeRange;
    }
};
pub const Event = struct { EventId: S, EventName: S, EventTime: ?f64 = null, EventSource: ?S = null, Username: ?S = null, CloudTrailEvent: ?S = null };
pub const Events = struct { Events: []const Event, NextToken: ?S = null };
test "CloudTrail lookup accepts a single attribute and ordered time range" {
    const attr = Attribute{ .AttributeKey = "EventName", .AttributeValue = "CreateBucket" };
    try (LookupOptions{ .LookupAttributes = &.{attr}, .MaxResults = 50 }).validate();
    try std.testing.expectError(error.TooManyAttributes, (LookupOptions{ .LookupAttributes = &.{ attr, attr } }).validate());
    try std.testing.expectError(error.InvalidLimit, (LookupOptions{ .MaxResults = 51 }).validate());
    try std.testing.expectError(error.InvalidTimeRange, (LookupOptions{ .StartTime = 2, .EndTime = 1 }).validate());
}

pub fn listTrails(c: *Client, a: A, token: ?S) !Page {
    return c.json(a, .ListTrails, .{ .NextToken = token }, Page);
}

pub fn describeTrails(c: *Client, a: A, options: DescribeOptions) !Description {
    return c.json(a, .DescribeTrails, options, Description);
}

pub fn lookupEvents(c: *Client, a: A, options: LookupOptions) !Events {
    try options.validate();
    return c.json(a, .LookupEvents, options, Events);
}
