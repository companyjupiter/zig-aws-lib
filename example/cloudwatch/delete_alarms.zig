const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.cloudwatch.deleteAlarms(client, a, &.{"zig-demo-high-jobs"});
    std.debug.print("Requested deletion of zig-demo-high-jobs\n", .{});
}
