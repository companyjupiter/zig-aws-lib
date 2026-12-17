const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ct = aws.cloudtrail;
    const trails = try ct.describeTrails(client, a, .{ .includeShadowTrails = false });
    for (trails.trailList) |trail| {
        const status = try ct.getTrailStatus(client, a, trail.TrailARN);
        const selectors = try ct.getEventSelectors(client, a, trail.TrailARN);
        std.debug.print("{s} logging={} delivery_error={} basic={d} advanced={d}\n", .{ trail.Name, status.IsLogging, if (status.LatestDeliveryError) |msg| msg.len != 0 else false, selectors.EventSelectors.len, selectors.AdvancedEventSelectors.len });
    }
}
