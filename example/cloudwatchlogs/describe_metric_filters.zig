const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const logs = aws.cloudwatchlogs;
    var token: ?[]const u8 = null;
    while (true) {
        const groups = try logs.describeLogGroups(client, a, .{ .nextToken = token });
        for (groups.logGroups) |group| {
            const name = group.logGroupName;
            std.debug.print("{s}\n", .{name});
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try logs.describeMetricFilters(client, a, .{ .logGroupName = name, .nextToken = cursor });
                for (page.metricFilters) |filter| {
                    for (filter.metricTransformations) |metric| std.debug.print("  {s} -> {s}/{s}\n", .{ filter.filterName, metric.metricNamespace, metric.metricName });
                }
                cursor = page.nextToken orelse break;
            }
            var sub_token: ?[]const u8 = null;
            while (true) {
                const subs = try aws.cloudwatchlogs.describeSubscriptionFilters(client, a, .{ .logGroupName = name, .nextToken = sub_token });
                for (subs.subscriptionFilters) |filter| std.debug.print("  Subscription {s} -> {s}\n", .{ filter.filterName, filter.destinationArn });
                sub_token = subs.nextToken orelse break;
            }
        }
        token = groups.nextToken orelse break;
    }
}
