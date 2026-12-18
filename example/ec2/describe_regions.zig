const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const regions = try aws.ec2.describeRegions(client, a);
    for (regions) |region| std.debug.print("{s} {s} {s}\n", .{ region.name, region.endpoint, region.opt_in_status orelse "unknown" });
}
