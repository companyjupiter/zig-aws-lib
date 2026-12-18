const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ec2 = aws.ec2;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try ec2.describeVpcs(client, a, .{ .next_token = token });
        for (page.vpcs) |vpc| {
            var cursor: ?[]const u8 = null;
            var count: usize = 0;
            while (true) {
                const groups = try ec2.describeSecurityGroups(client, a, vpc.id, .{ .next_token = cursor });
                for (groups.groups) |group| std.debug.print("{s} {s} {s}\n", .{ group.vpc_id, group.id, group.name });
                count += groups.groups.len;
                cursor = groups.next_token orelse break;
            }
            std.debug.print("{s}: {d} security groups\n", .{ vpc.id, count });
        }
        token = page.next_token orelse break;
    }
}
