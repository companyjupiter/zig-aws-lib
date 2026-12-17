//! CloudWatch custom metrics using AWS JSON 1.0.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const Allocator = std.mem.Allocator;

pub const Dashboard = struct { DashboardName: S, DashboardArn: S, DashboardBody: S };
pub const DashboardPage = struct { DashboardEntries: []const struct { DashboardName: S, DashboardArn: S, Size: ?u64 = null } = &.{}, NextToken: ?S = null };
pub const ValidationMessage = struct { DataPath: ?S = null, Message: S };

fn validateDashboard(name: S) !void {
    if (name.len == 0 or name.len > 255) return error.InvalidDashboardName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidDashboardName;
}
pub fn listDashboards(c: *Client, a: Allocator, prefix: ?S, token: ?S) !DashboardPage {
    const page = try c.json(a, .ListDashboards, .{ .DashboardNamePrefix = prefix, .NextToken = token }, DashboardPage);
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, token orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn getDashboard(c: *Client, a: Allocator, name: S) !Dashboard {
    try validateDashboard(name);
    return c.json(a, .GetDashboard, .{ .DashboardName = name }, Dashboard);
}
/// Replaces the entire dashboard. Inspect the returned validation messages.
pub fn putDashboard(c: *Client, a: Allocator, name: S, body: S) ![]const ValidationMessage {
    try validateDashboard(name);
    const reply = try c.json(a, .PutDashboard, .{ .DashboardName = name, .DashboardBody = body }, struct { DashboardValidationMessages: []const ValidationMessage = &.{} });
    return reply.DashboardValidationMessages;
}
pub fn deleteDashboards(c: *Client, a: Allocator, names: []const S) !void {
    if (names.len == 0 or names.len > 100) return error.InvalidDashboardCount;
    for (names) |name| try validateDashboard(name);
    return c.json(a, .DeleteDashboards, .{ .DashboardNames = names }, void);
}

pub const Dimension = struct { Name: S, Value: S };
pub const Metric = struct { Namespace: S, MetricName: S, Dimensions: []const Dimension = &.{} };
pub const Datum = struct { MetricName: S, Value: f64, Unit: ?S = null, Dimensions: ?[]const Dimension = null };
pub const List = struct { Namespace: ?S = null, MetricName: ?S = null, NextToken: ?S = null };
pub const Page = struct { Metrics: []const Metric = &.{}, NextToken: ?S = null };

pub fn putMetricData(client: *Client, a: Allocator, namespace: S, data: []const Datum) !void {
    if (namespace.len == 0 or namespace.len > 255) return error.InvalidNamespace;
    if (data.len == 0 or data.len > 1000) return error.InvalidBatchSize;
    for (data) |datum| {
        if (datum.MetricName.len == 0 or datum.MetricName.len > 255) return error.InvalidMetricName;
        if (!std.math.isFinite(datum.Value) or @abs(datum.Value) > 0x1p360) return error.InvalidMetricValue;
        if (datum.Dimensions) |dims| if (dims.len > 30) return error.InvalidDimensions;
    }
    return client.json(a, .PutMetricData, .{ .Namespace = namespace, .MetricData = data }, void);
}

pub fn listMetrics(client: *Client, a: Allocator, options: List) !Page {
    const page = try client.json(a, .ListMetrics, options, Page);
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, options.NextToken orelse "")) return error.InvalidNextToken;
    return page;
}

/// Single-metric alarms with a fixed threshold. Period is in seconds.
pub const AlarmOptions = struct {
    AlarmName: S,
    Namespace: S,
    MetricName: S,
    Statistic: enum { SampleCount, Average, Sum, Minimum, Maximum },
    ComparisonOperator: enum { GreaterThanOrEqualToThreshold, GreaterThanThreshold, LessThanThreshold, LessThanOrEqualToThreshold },
    Threshold: f64,
    Period: u32,
    EvaluationPeriods: u32,
    Dimensions: ?[]const Dimension = null,
    ActionsEnabled: bool = false,
    AlarmActions: ?[]const S = null,
    fn validate(self: AlarmOptions) !void {
        if (self.AlarmName.len == 0) return error.InvalidAlarmName;
        if (self.EvaluationPeriods == 0) return error.InvalidEvaluationPeriods;
        if (self.Period != 10 and self.Period != 20 and self.Period != 30 and (self.Period == 0 or self.Period % 60 != 0)) return error.InvalidPeriod;
        if (!std.math.isFinite(self.Threshold)) return error.InvalidThreshold;
    }
};
pub const Alarm = struct {
    AlarmName: S,
    AlarmArn: ?S = null,
    StateValue: S,
    ActionsEnabled: ?bool = null,
    MetricName: ?S = null,
    Namespace: ?S = null,
    Threshold: ?f64 = null,
};
pub const AlarmPage = struct { MetricAlarms: []const Alarm = &.{}, NextToken: ?S = null };
pub const AlarmQuery = struct { AlarmNames: ?[]const S = null, AlarmNamePrefix: ?S = null, MaxRecords: ?u32 = null, NextToken: ?S = null };

/// Replaces the configuration when the name already exists.
pub fn putMetricAlarm(client: *Client, a: Allocator, options: AlarmOptions) !void {
    try options.validate();
    return client.json(a, .PutMetricAlarm, options, void);
}
pub fn describeAlarms(client: *Client, a: Allocator, query: AlarmQuery) !AlarmPage {
    if (query.AlarmNames != null and query.AlarmNamePrefix != null) return error.ConflictingAlarmFilters;
    if (query.MaxRecords) |n| if (n == 0 or n > 100) return error.InvalidPageSize;
    const page = try client.json(a, .DescribeAlarms, query, AlarmPage);
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, query.NextToken orelse "")) return error.InvalidNextToken;
    return page;
}
fn validateActionTargets(targets: []const S) !void {
    if (targets.len == 0 or targets.len > 100) return error.InvalidAlarmCount;
    for (targets) |target| if (target.len == 0) return error.InvalidAlarmName;
}
pub fn enableAlarmActions(client: *Client, a: Allocator, names: []const S) !void {
    try validateActionTargets(names);
    return client.json(a, .EnableAlarmActions, .{ .AlarmNames = names }, void);
}
pub fn disableAlarmActions(client: *Client, a: Allocator, names: []const S) !void {
    try validateActionTargets(names);
    return client.json(a, .DisableAlarmActions, .{ .AlarmNames = names }, void);
}
pub fn deleteAlarms(client: *Client, a: Allocator, names: []const S) !void {
    if (names.len == 0 or names.len > 100) return error.InvalidAlarmCount;
    return client.json(a, .DeleteAlarms, .{ .AlarmNames = names }, void);
}

test "CloudWatch alarm periods include high resolution intervals and whole minutes" {
    var alarm: AlarmOptions = .{ .AlarmName = "demo", .Namespace = "Demo", .MetricName = "Jobs", .Statistic = .Maximum, .ComparisonOperator = .GreaterThanThreshold, .Threshold = 5, .Period = 60, .EvaluationPeriods = 1 };
    for ([_]u32{ 10, 20, 30, 60, 300 }) |seconds| {
        alarm.Period = seconds;
        try alarm.validate();
    }
    for ([_]u32{ 0, 5, 59, 61 }) |seconds| {
        alarm.Period = seconds;
        try std.testing.expectError(error.InvalidPeriod, alarm.validate());
    }
    alarm.Period = 60;
    alarm.Threshold = std.math.inf(f64);
    try std.testing.expectError(error.InvalidThreshold, alarm.validate());
}
test "CloudWatch alarm requests check filters and deletion batch size" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    const names: [101]S = @splat("demo");
    try std.testing.expectError(error.InvalidAlarmCount, deleteAlarms(&client, a, &names));
    try std.testing.expectError(error.InvalidAlarmCount, deleteAlarms(&client, a, &.{}));
    try std.testing.expectError(error.MissingCredentials, deleteAlarms(&client, a, names[0..100]));
    try std.testing.expectError(error.ConflictingAlarmFilters, describeAlarms(&client, a, .{ .AlarmNames = &.{"demo"}, .AlarmNamePrefix = "d" }));
    try std.testing.expectError(error.InvalidPageSize, describeAlarms(&client, a, .{ .MaxRecords = 101 }));
}

test "CloudWatch rejects nonfinite and oversized scalar values" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var c = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer c.deinit();
    for ([_]f64{ std.math.nan(f64), std.math.inf(f64), -0x1p361 }) |bad| {
        try std.testing.expectError(error.InvalidMetricValue, putMetricData(&c, a, "Demo", &.{.{ .MetricName = "Jobs", .Value = bad }}));
    }
    try std.testing.expectError(error.MissingCredentials, putMetricData(&c, a, "Demo", &.{.{ .MetricName = "Jobs", .Value = 0x1p360 }}));
}

test "CloudWatch dashboard names accept up to 255 characters" {
    const name: [256]u8 = @splat('a');
    try validateDashboard(name[0..255]);
    try validateDashboard("zig_demo-1");
    try std.testing.expectError(error.InvalidDashboardName, validateDashboard(&name));
    try std.testing.expectError(error.InvalidDashboardName, validateDashboard("a/b"));
}

test "CloudWatch action targets require one to 100 names" {
    var targets: [101]S = undefined;
    @memset(&targets, "demo");
    try validateActionTargets(targets[0..100]);
    try std.testing.expectError(error.InvalidAlarmCount, validateActionTargets(&targets));
    try std.testing.expectError(error.InvalidAlarmCount, validateActionTargets(&.{}));
    try std.testing.expectError(error.InvalidAlarmName, validateActionTargets(&.{ "ok", "" }));
}
