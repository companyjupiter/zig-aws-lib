const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const elb = aws.elbv2;
    var marker: ?[]const u8 = null;
    while (true) {
        const groups = try elb.describeTargetGroups(client, a, null, marker);
        for (groups.items) |group| {
            const targets = try elb.describeTargetHealth(client, a, group.arn);
            var healthy: usize = 0;
            for (targets) |target| {
                if (std.mem.eql(u8, target.state, "healthy")) {
                    healthy += 1;
                } else {
                    std.debug.print("{s} {s}: {s} ({s})\n", .{ group.name, target.id, target.state, target.reason orelse "no reason supplied" });
                }
            }
            std.debug.print("{s}: {d}/{d} healthy\n", .{ group.name, healthy, targets.len });
        }
        marker = groups.next_token orelse break;
    }
}
