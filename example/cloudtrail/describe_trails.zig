const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cloudtrail.describeTrails(client, a, .{ .includeShadowTrails = false });
    std.debug.print("trailList: {d}\n", .{result.trailList.len});
}
