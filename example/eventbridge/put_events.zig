const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.eventbridge.putEvents(client, a, &.{.{ .Source = "zig.demo", .DetailType = "Job", .Detail = "{}", .EventBusName = "zig-demo" }});
}
