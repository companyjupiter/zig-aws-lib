const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const matches = try aws.cloudwatchlogs.testMetricFilter(client, a, "ERROR", &.{ "ERROR sample", "INFO other" });
    std.debug.print("{d} matches\n", .{matches.len});
    for (matches) |match| std.debug.print("Event {d}\n", .{match.eventNumber});
}
