const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.scheduler.getScheduleGroup(client, a, "default");
    std.debug.print("{s} {s}\n", .{ info.Arn, info.State });
}
