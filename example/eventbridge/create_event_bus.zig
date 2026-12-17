const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.eventbridge.createEventBus(client, a, "zig-demo");
    std.debug.print("EventBusArn: {s}\n", .{result.EventBusArn});
}
