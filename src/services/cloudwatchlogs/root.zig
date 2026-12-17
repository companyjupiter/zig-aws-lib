//! CloudWatch Logs. All timestamps are Unix milliseconds.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const EventFilter = struct {
    logGroupName: S,
    filterPattern: ?S = null,
    logStreamNamePrefix: ?S = null,
    startTime: ?i64 = null,
    endTime: ?i64 = null,
    nextToken: ?S = null,
    limit: ?u32 = null,
};
pub const FilteredEvent = struct { logStreamName: S, timestamp: i64, message: S, eventId: ?S = null, ingestionTime: ?i64 = null };
pub const FilteredEvents = struct { events: []const FilteredEvent = &.{}, nextToken: ?S = null };
fn validateEventFilter(options: EventFilter) !void {
    if (options.limit) |n| if (n == 0 or n > 10000) return error.InvalidPageSize;
    if ((options.startTime orelse 0) < 0 or (options.endTime orelse std.math.maxInt(i64)) < (options.startTime orelse 0)) return error.InvalidTimeRange;
}
/// Continue with nextToken even when a page contains no matching events.
pub fn filterLogEvents(c: *Client, a: A, options: EventFilter) !FilteredEvents {
    try validateEventFilter(options);
    const page = try c.json(a, .FilterLogEvents, options, FilteredEvents);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}

pub const Event = struct { timestamp: i64, message: S };
pub const Query = struct { logGroupName: S, logStreamName: S, startFromHead: ?bool = null, nextToken: ?S = null, limit: ?u32 = null, startTime: ?i64 = null, endTime: ?i64 = null };
pub const Page = struct { events: []const Event, nextForwardToken: ?S = null, nextBackwardToken: ?S = null };

fn validateRetention(days: u32) !void {
    switch (days) {
        1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653 => {},
        else => return error.InvalidRetentionDays,
    }
}
/// Events older than this policy can be deleted.
pub fn putRetentionPolicy(c: *Client, a: A, group: S, days: u32) !void {
    try validateRetention(days);
    return c.json(a, .PutRetentionPolicy, .{ .logGroupName = group, .retentionInDays = days }, void);
}
/// Keep log events indefinitely. Previously deleted events cannot be restored.
pub fn deleteRetentionPolicy(c: *Client, a: A, group: S) !void {
    return c.json(a, .DeleteRetentionPolicy, .{ .logGroupName = group }, void);
}

pub fn createLogGroup(c: *Client, a: A, group: S) !void {
    return c.json(a, .CreateLogGroup, .{ .logGroupName = group }, void);
}
pub fn deleteLogGroup(c: *Client, a: A, group: S) !void {
    return c.json(a, .DeleteLogGroup, .{ .logGroupName = group }, void);
}
pub fn createLogStream(c: *Client, a: A, group: S, stream: S) !void {
    return c.json(a, .CreateLogStream, .{ .logGroupName = group, .logStreamName = stream }, void);
}
pub const GroupOptions = struct { logGroupNamePrefix: ?S = null, nextToken: ?S = null, limit: ?u32 = null };
pub const StreamOptions = struct { logGroupName: S, logStreamNamePrefix: ?S = null, descending: ?bool = null, nextToken: ?S = null, limit: ?u32 = null };
pub const Group = struct { logGroupName: S, arn: ?S = null, retentionInDays: ?u32 = null, storedBytes: ?u64 = null };
pub const Stream = struct { logStreamName: S, arn: ?S = null, creationTime: ?i64 = null, lastEventTimestamp: ?i64 = null };
pub const Groups = struct { logGroups: []const Group = &.{}, nextToken: ?S = null };
pub const Streams = struct { logStreams: []const Stream = &.{}, nextToken: ?S = null };

fn checkLimit(limit: ?u32) !void {
    if (limit) |size| if (size == 0 or size > 50) return error.InvalidPageSize;
}
fn checkToken(current: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, current orelse "", token)) return error.InvalidNextToken;
}
pub const FilterOptions = struct { logGroupName: S, filterNamePrefix: ?S = null, nextToken: ?S = null, limit: ?u32 = null };
pub const MetricFilters = struct { metricFilters: []const struct { filterName: S, filterPattern: S, metricTransformations: []const struct { metricName: S, metricNamespace: S, metricValue: S } = &.{} } = &.{}, nextToken: ?S = null };
pub const SubscriptionFilters = struct { subscriptionFilters: []const struct { filterName: S, filterPattern: S, destinationArn: S } = &.{}, nextToken: ?S = null };
pub const Match = struct { eventNumber: u32, eventMessage: S };
pub fn describeMetricFilters(c: *Client, a: A, options: FilterOptions) !MetricFilters {
    try checkLimit(options.limit);
    const page = try c.json(a, .DescribeMetricFilters, options, MetricFilters);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}
pub fn describeSubscriptionFilters(c: *Client, a: A, options: FilterOptions) !SubscriptionFilters {
    try checkLimit(options.limit);
    const page = try c.json(a, .DescribeSubscriptionFilters, options, SubscriptionFilters);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}
fn checkMessageCount(count: usize) !void {
    if (count == 0 or count > 50) return error.InvalidMessageCount;
}
/// Sends sample messages to the regional Logs endpoint.
pub fn testMetricFilter(c: *Client, a: A, pattern: S, messages: []const S) ![]const Match {
    try checkMessageCount(messages.len);
    return (try c.json(a, .TestMetricFilter, .{ .filterPattern = pattern, .logEventMessages = messages }, struct { matches: []const Match = &.{} })).matches;
}

pub fn describeLogGroups(c: *Client, a: A, options: GroupOptions) !Groups {
    try checkLimit(options.limit);
    const page = try c.json(a, .DescribeLogGroups, options, Groups);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}
pub fn describeLogStreams(c: *Client, a: A, options: StreamOptions) !Streams {
    try checkLimit(options.limit);
    const page = try c.json(a, .DescribeLogStreams, options, Streams);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}
/// Deleting a stream removes its events.
pub fn deleteLogStream(c: *Client, a: A, group: S, stream: S) !void {
    return c.json(a, .DeleteLogStream, .{ .logGroupName = group, .logStreamName = stream }, void);
}

fn validate(events: []const Event) !void {
    if (events.len == 0 or events.len > 10000) return error.InvalidBatchSize;
    var previous: i64 = 0;
    var remaining: usize = 1048576;
    for (events) |event| {
        if (event.timestamp < previous) return error.InvalidTimestamp;
        if (event.message.len == 0 or event.message.len + 26 > remaining) return error.InvalidMessage;
        remaining -= event.message.len + 26;
        previous = event.timestamp;
    }
    if (previous - events[0].timestamp > 86400000) return error.InvalidTimeRange;
}
/// A partial rejection can leave accepted events in the stream.
pub fn putLogEvents(c: *Client, a: A, group: S, stream: S, events: []const Event) !void {
    try validate(events);
    const response = try c.json(a, .PutLogEvents, .{ .logGroupName = group, .logStreamName = stream, .logEvents = events }, struct { rejectedLogEventsInfo: ?struct { tooNewLogEventStartIndex: ?u32 = null, tooOldLogEventEndIndex: ?u32 = null, expiredLogEventEndIndex: ?u32 = null } = null });
    if (response.rejectedLogEventsInfo) |info| {
        if (info.tooNewLogEventStartIndex != null or info.tooOldLogEventEndIndex != null or info.expiredLogEventEndIndex != null) return error.RejectedLogEvents;
    }
}
pub fn getLogEvents(c: *Client, a: A, query: Query) !Page {
    return c.json(a, .GetLogEvents, query, Page);
}
test "Log events reject decreasing timestamps and allow ties" {
    const first = Event{ .timestamp = 1, .message = "hello" };
    try validate(&.{ first, first });
    try std.testing.expectError(error.InvalidTimestamp, validate(&.{ first, .{ .timestamp = 0, .message = "earlier" } }));
    try std.testing.expectError(error.InvalidTimeRange, validate(&.{ first, .{ .timestamp = 86400002, .message = "later" } }));
}

test "Log inventory page size permits 1 to 50 entries" {
    try checkLimit(null);
    try checkLimit(1);
    try checkLimit(50);
    try std.testing.expectError(error.InvalidPageSize, checkLimit(0));
    try std.testing.expectError(error.InvalidPageSize, checkLimit(51));
}
test "Log inventory cursors must advance" {
    try checkToken(null, null);
    try checkToken("a", "b");
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", ""));
}

test "CloudWatch Logs retention accepts discrete day counts" {
    try validateRetention(1);
    try validateRetention(7);
    try validateRetention(3653);
    try std.testing.expectError(error.InvalidRetentionDays, validateRetention(0));
    try std.testing.expectError(error.InvalidRetentionDays, validateRetention(2));
}

test "CloudWatch Logs filter samples allow one through fifty events" {
    try checkMessageCount(1);
    try checkMessageCount(50);
    try std.testing.expectError(error.InvalidMessageCount, checkMessageCount(0));
    try std.testing.expectError(error.InvalidMessageCount, checkMessageCount(51));
}

test "CloudWatch Logs event search bounds" {
    var options = EventFilter{ .logGroupName = "group", .limit = 10000, .startTime = 2, .endTime = 3 };
    try validateEventFilter(options);
    options.limit = 10001;
    try std.testing.expectError(error.InvalidPageSize, validateEventFilter(options));
    options.limit = 0;
    try std.testing.expectError(error.InvalidPageSize, validateEventFilter(options));
    options.limit = null;
    options.endTime = 1;
    try std.testing.expectError(error.InvalidTimeRange, validateEventFilter(options));
}
