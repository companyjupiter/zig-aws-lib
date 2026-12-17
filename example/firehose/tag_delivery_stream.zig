const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.firehose.tagDeliveryStream(client, a, "zig-demo", &.{.{ .Key = "owner", .Value = "analytics" }});
    std.debug.print("Set owner on zig-demo\n", .{});
}
