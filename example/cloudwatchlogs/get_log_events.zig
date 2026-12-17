const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cloudwatchlogs.getLogEvents(client, a, .{ .logGroupName = "zig-demo", .logStreamName = "jobs" });
    std.debug.print("events: {d}\n", .{result.events.len});
}
