const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cw = aws.cloudwatch;
    const name = "zig-demo-high-jobs";
    const query = cw.AlarmQuery{ .AlarmNames = &.{name} };
    const before = try cw.describeAlarms(client, a, query);
    if (before.MetricAlarms.len != 1) return error.ExpectedDemoAlarm;
    if (before.MetricAlarms[0].ActionsEnabled == false) {
        std.debug.print("{s}: actions already disabled\n", .{name});
        return;
    }
    try cw.disableAlarmActions(client, a, &.{name});
    const after = try cw.describeAlarms(client, a, query);
    if (after.MetricAlarms.len != 1 or after.MetricAlarms[0].ActionsEnabled != false) return error.ActionChangeNotVisible;
    std.debug.print("{s}: actions disabled\n", .{name});
}
