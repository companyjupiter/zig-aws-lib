const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cw = aws.cloudwatch;
    // Choose a unique demo name. PutMetricAlarm replaces an existing configuration.
    const name = "zig-demo-high-jobs";
    try cw.putMetricAlarm(client, a, .{
        .AlarmName = name,
        .Namespace = "Demo",
        .MetricName = "Jobs",
        .Statistic = .Maximum,
        .Period = 60,
        .EvaluationPeriods = 1,
        .Threshold = 40,
        .ComparisonOperator = .GreaterThanThreshold,
        .ActionsEnabled = false,
    });
    const page = try cw.describeAlarms(client, a, .{ .AlarmNames = &.{name} });
    for (page.MetricAlarms) |alarm| {
        if (std.mem.eql(u8, alarm.AlarmName, name)) {
            std.debug.print("{s} {s}\n", .{ alarm.AlarmName, alarm.StateValue });
            return;
        }
    }
    return error.AlarmNotVisible;
}
