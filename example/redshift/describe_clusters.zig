const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.redshift.describeClusters(client, a, .{ .marker = marker });
        for (page.items) |item| {
            var vpc: []const u8 = "unknown";
            if (item.subnet_group) |group| {
                const subnets = try aws.redshift.describeClusterSubnetGroups(client, a, .{ .name = group });
                if (subnets.items.len == 1) vpc = subnets.items[0].vpc_id orelse "unknown";
            }
            std.debug.print("{s} {s} {s} VPC={s}\n", .{ item.id, item.node_type, item.status, vpc });
        }
        marker = page.marker orelse break;
    }
}
