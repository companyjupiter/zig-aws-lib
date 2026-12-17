//! CloudWatch custom metrics using AWS JSON 1.0.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const Allocator = std.mem.Allocator;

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
