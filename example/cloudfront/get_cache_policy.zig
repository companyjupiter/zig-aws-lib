const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const policy = try aws.cloudfront.getCachePolicy(client, a, "658327ea-f89d-4fab-a63d-7e88639e58f6");
    std.debug.print("{s} minimum TTL {d} seconds\n", .{ policy.name, policy.min_ttl });
}
