const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const region = try aws.account.getRegionOptStatus(client, a, client.region);
    std.debug.print("{s}: {s}\n", .{ region.RegionName, region.RegionOptStatus });
}
