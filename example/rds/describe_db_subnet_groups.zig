const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const groups = try aws.rds.describeDBSubnetGroups(client, a, .{ .marker = marker });
        for (groups.items) |group| {
            std.debug.print("{s} {s} VPC={s} members={d}\n", .{ group.name, group.status, group.vpc_id, group.subnet_ids.len });
            var token: ?[]const u8 = null;
            while (true) {
                const page = try aws.ec2.describeSubnets(client, a, group.vpc_id, .{ .next_token = token });
                for (page.subnets) |subnet| {
                    if (!std.mem.eql(u8, subnet.vpc_id, group.vpc_id)) continue;
                    var member = false;
                    for (group.subnet_ids) |id| {
                        if (std.mem.eql(u8, id, subnet.id)) member = true;
                    }
                    std.debug.print("  {s} {s} free IPv4={d} listed member={}\n", .{ subnet.id, subnet.zone, subnet.available_ipv4, member });
                }
                token = page.next_token orelse break;
            }
        }
        marker = groups.marker orelse break;
    }
}
