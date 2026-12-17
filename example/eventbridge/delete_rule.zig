const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Only delete your own test rule after removing all targets.
    try aws.eventbridge.deleteRule(client, a, "zig-demo-jobs", null);
    std.debug.print("Deleted the demo rule\n", .{});
}
