const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, _: std.mem.Allocator) !void {
    const ids = [_][]const u8{"i-0123456789abcdef0"};
    try aws.ec2.waitForInstances(client, &ids, .running, .{ .min_delay_ms = 5_000 });
    std.debug.print("{d} instance(s) running\n", .{ids.len});
}
