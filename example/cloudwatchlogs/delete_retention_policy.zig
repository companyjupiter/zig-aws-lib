const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const group = "zig-demo";
    try aws.cloudwatchlogs.deleteRetentionPolicy(client, a, group);
    std.debug.print("{s}: events no longer expire\n", .{group});
}
