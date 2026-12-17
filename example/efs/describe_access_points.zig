const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const id = "fs-0123456789abcdef0";
    var point_token: ?[]const u8 = null;
    while (true) {
        const points = try aws.efs.describeAccessPoints(client, a, id, point_token);
        for (points.AccessPoints) |point| std.debug.print("  {s} {s}\n", .{ point.AccessPointId, point.LifeCycleState });
        point_token = points.NextToken orelse break;
    }
}
