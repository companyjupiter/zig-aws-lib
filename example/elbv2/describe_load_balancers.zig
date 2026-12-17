const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const balancers = try aws.elbv2.describeLoadBalancers(client, a, marker);
        for (balancers.items) |lb| {
            std.debug.print("{s} ({s})\n", .{ lb.name, lb.kind });
            var listener_marker: ?[]const u8 = null;
            while (true) {
                const listeners = try aws.elbv2.describeListeners(client, a, lb.arn, listener_marker);
                for (listeners.items) |listener| std.debug.print("  {s} port={?}\n", .{ listener.protocol orelse "unspecified", listener.port });
                listener_marker = listeners.next_token orelse break;
            }
            var target_marker: ?[]const u8 = null;
            while (true) {
                const targets = try aws.elbv2.describeTargetGroups(client, a, lb.arn, target_marker);
                for (targets.items) |target| std.debug.print("  {s} {s}\n", .{ target.name, target.target_type orelse "unknown" });
                target_marker = targets.next_token orelse break;
            }
        }
        marker = balancers.next_token orelse break;
    }
}
