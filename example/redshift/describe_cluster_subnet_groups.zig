const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.redshift.describeClusterSubnetGroups(client, a, .{ .marker = marker });
        for (page.items) |item| {
            std.debug.print("{s}: {s}\n", .{ item.name, item.vpc_id orelse "unknown" });
        }
        marker = page.marker orelse break;
    }
}
