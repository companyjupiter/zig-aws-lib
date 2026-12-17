const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Use a disposable group. Older events can be deleted.
    const group = "zig-demo";
    try aws.cloudwatchlogs.putRetentionPolicy(client, a, group, 7);
    std.debug.print("{s}: set retention to seven days\n", .{group});
}
