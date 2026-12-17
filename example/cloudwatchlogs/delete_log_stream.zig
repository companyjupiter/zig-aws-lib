const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Confirm this is a disposable stream. All of its events will be removed.
    try aws.cloudwatchlogs.deleteLogStream(client, a, "zig-demo", "jobs");
    std.debug.print("Deleted jobs in zig-demo\n", .{});
}
