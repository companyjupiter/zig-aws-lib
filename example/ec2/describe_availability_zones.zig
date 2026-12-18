const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const regions = try aws.ec2.describeRegions(client, a);
    for (regions) |region| {
        if (!std.mem.eql(u8, region.name, client.region)) continue;
        std.debug.print("{s} ({s})\n", .{ region.name, region.endpoint });
        const zones = try aws.ec2.describeAvailabilityZones(client, a);
        var available: usize = 0;
        for (zones) |zone| {
            if (!std.mem.eql(u8, zone.region, region.name)) return error.UnexpectedRegion;
            if (std.mem.eql(u8, zone.state, "available")) available += 1;
            std.debug.print("{s} ({s}) {s}\n", .{ zone.name, zone.id, zone.state });
        }
        std.debug.print("{d} of {d} zones available\n", .{ available, zones.len });
        return;
    }
    return error.RegionNotEnabled;
}
