const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const groups = try aws.autoscaling.describeAutoScalingGroups(client, a, token);
        for (groups.items) |group| {
            const name = group.name;
            std.debug.print("{s} min={d} desired={d} max={d}\n", .{ name, group.min_size, group.desired, group.max_size });
            var policy_token: ?[]const u8 = null;
            while (true) {
                const policies = try aws.autoscaling.describePolicies(client, a, name, policy_token);
                for (policies.items) |policy| std.debug.print("  {s} {s}\n", .{ policy.name, policy.kind orelse "unknown" });
                policy_token = policies.next_token orelse break;
            }
            var activity_token: ?[]const u8 = null;
            while (true) {
                const activities = try aws.autoscaling.describeScalingActivities(client, a, name, activity_token);
                for (activities.items) |activity| std.debug.print("  {s} {s}\n", .{ activity.id, activity.status });
                activity_token = activities.next_token orelse break;
            }
        }
        token = groups.next_token orelse break;
    }
}
