const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const id: ?[]const u8 = null;
    var cursor: ?[]const u8 = null;
    var total: u64 = 0;
    while (true) {
        const page = try aws.ec2.describeSubnets(client, a, id, .{ .next_token = cursor });
        for (page.subnets) |subnet| {
            total += subnet.available_ipv4;
            std.debug.print("{s} {s} {s} available={d}\n", .{ subnet.vpc_id, subnet.id, subnet.zone, subnet.available_ipv4 });
        }
        cursor = page.next_token orelse break;
    }
    std.debug.print("Available IPv4 addresses in listed subnets: {d}\n", .{total});
}
