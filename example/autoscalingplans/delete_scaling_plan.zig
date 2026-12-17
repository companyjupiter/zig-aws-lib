const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.autoscalingplans.deleteScalingPlan(client, a, "zig-demo", 1);
    std.debug.print("Requested deletion of zig-demo version 1\n", .{});
}
