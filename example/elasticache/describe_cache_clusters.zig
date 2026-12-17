const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cache = aws.elasticache;
    var groups = std.StringHashMapUnmanaged([]const u8).empty;
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try cache.describeReplicationGroups(client, a, .{ .marker = marker });
        for (page.items) |group| try groups.put(a, group.id, group.status);
        marker = page.marker orelse break;
    }
    var cursor: ?[]const u8 = null;
    while (true) {
        const page = try cache.describeCacheClusters(client, a, .{ .marker = cursor });
        for (page.items) |cluster| {
            std.debug.print("{s} ({s}) {s}", .{ cluster.id, cluster.engine, cluster.status });
            if (cluster.replication_group_id) |id| std.debug.print(" group {s} ({s})", .{ id, groups.get(id) orelse "unknown" });
            std.debug.print("\n", .{});
        }
        cursor = page.marker orelse break;
    }
}
