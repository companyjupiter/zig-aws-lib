const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const page = try aws.cloudwatch.listMetrics(client, a, .{ .Namespace = "Demo" });
    for (page.Metrics) |metric| std.debug.print("{s}\n", .{metric.MetricName});
}
