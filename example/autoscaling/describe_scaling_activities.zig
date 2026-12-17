const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "zig-demo";
    var activity_token: ?[]const u8 = null;
    while (true) {
        const activities = try aws.autoscaling.describeScalingActivities(client, a, name, activity_token);
        for (activities.items) |activity| std.debug.print("  {s} {s}\n", .{ activity.id, activity.status });
        activity_token = activities.next_token orelse break;
    }
}
