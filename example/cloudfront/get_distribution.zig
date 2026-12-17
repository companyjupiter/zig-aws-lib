const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const item = try aws.cloudfront.getDistribution(client, a, "EEXAMPLE123");
    std.debug.print("{s} {s}\n", .{ item.domain, item.status });
}
