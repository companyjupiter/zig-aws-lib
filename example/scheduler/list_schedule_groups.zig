const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const groups = try aws.scheduler.listScheduleGroups(client, a, token);
        for (groups.ScheduleGroups) |group| {
            const name = group.Name;
            std.debug.print("{s} {s}\n", .{ name, group.State });
            var cursor: ?[]const u8 = null;
            while (true) {
                const jobs = try aws.scheduler.listSchedules(client, a, name, cursor);
                for (jobs.Schedules) |job| std.debug.print("  {s} {s}\n", .{ job.Name, job.State });
                cursor = jobs.NextToken orelse break;
            }
        }
        token = groups.NextToken orelse break;
    }
}
