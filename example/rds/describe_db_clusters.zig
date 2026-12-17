const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.rds.describeDBClusters(client, a, .{ .marker = marker });
        for (page.items) |cluster| std.debug.print("{s} {s} {s}\n", .{ cluster.id, cluster.engine, cluster.status });
        marker = page.marker orelse break;
    }
}
