const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const scheduler = aws.scheduler;
    var token: ?[]const u8 = null;
    while (true) {
        const groups = try scheduler.listScheduleGroups(client, a, token);
        for (groups.ScheduleGroups) |group| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const jobs = try scheduler.listSchedules(client, a, group.Name, cursor);
                for (jobs.Schedules) |job| {
                    const detail = try scheduler.getSchedule(client, a, group.Name, job.Name);
                    std.debug.print("{s}/{s} {s}: {s} ({s}) -> {s}\n", .{ group.Name, job.Name, detail.State, detail.ScheduleExpression, detail.ScheduleExpressionTimezone orelse "UTC", detail.Target.Arn });
                    if (detail.FlexibleTimeWindow.MaximumWindowInMinutes) |minutes| std.debug.print("  flexible window: {d} min\n", .{minutes});
                }
                cursor = jobs.NextToken orelse break;
            }
        }
        token = groups.NextToken orelse break;
    }
}
