const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const scaling = aws.autoscaling;
    var token: ?[]const u8 = null;
    while (true) {
        const groups = try scaling.describeAutoScalingGroups(client, a, token);
        for (groups.items) |group| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try scaling.describeScheduledActions(client, a, group.name, cursor);
                for (page.items) |action| {
                    std.debug.print("{s} / {s} start={s} recurrence={s} zone={s} current={d}\n", .{ group.name, action.name, action.start_time orelse "unspecified", action.recurrence orelse "once", action.time_zone orelse "UTC", group.desired });
                    if (action.min_size) |n| std.debug.print("  minimum={d}\n", .{n});
                    if (action.max_size) |n| std.debug.print("  maximum={d}\n", .{n});
                    if (action.desired) |n| std.debug.print("  scheduled desired={d}\n", .{n});
                }
                cursor = page.next_token orelse break;
            }
        }
        token = groups.next_token orelse break;
    }
}
