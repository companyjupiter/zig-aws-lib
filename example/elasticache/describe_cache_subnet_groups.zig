const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.elasticache.describeCacheSubnetGroups(client, a, .{ .marker = marker });
        for (page.items) |group| std.debug.print("{s} {s}\n", .{ group.name, group.vpc_id orelse "no VPC" });
        marker = page.marker orelse break;
    }
}
