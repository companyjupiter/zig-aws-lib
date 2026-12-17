const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.eventbridge.putEvents(client, a, &.{.{ .Source = "zig.demo", .DetailType = "Job", .Detail = "{}", .EventBusName = "zig-demo" }});
    if (result.hasFailures()) return error.EventRejected;
    std.debug.print("Published events: {d}\n", .{result.Entries.len});
}
