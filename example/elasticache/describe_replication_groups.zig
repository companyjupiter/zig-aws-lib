const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.elasticache.describeReplicationGroups(client, a, .{ .marker = marker });
        for (page.items) |group| std.debug.print("{s} {s}\n", .{ group.id, group.status });
        marker = page.marker orelse break;
    }
}
