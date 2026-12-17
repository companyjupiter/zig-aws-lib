const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "zig-demo";
    var sub_token: ?[]const u8 = null;
    while (true) {
        const subs = try aws.cloudwatchlogs.describeSubscriptionFilters(client, a, .{ .logGroupName = name, .nextToken = sub_token });
        for (subs.subscriptionFilters) |filter| std.debug.print("  Subscription {s} -> {s}\n", .{ filter.filterName, filter.destinationArn });
        sub_token = subs.nextToken orelse break;
    }
}
