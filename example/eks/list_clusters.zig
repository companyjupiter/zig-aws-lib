const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const clusters = try aws.eks.listClusters(client, a, token);
        for (clusters.clusters) |name| {
            const info = try aws.eks.describeCluster(client, a, name);
            std.debug.print("{s} Kubernetes {s} {s}\n", .{ name, info.version orelse "unknown", info.status orelse "unknown" });
            var cursor: ?[]const u8 = null;
            var count: usize = 0;
            while (true) {
                const page = try aws.eks.listNodegroups(client, a, name, cursor);
                for (page.nodegroups) |group| std.debug.print("  {s}\n", .{group});
                count += page.nodegroups.len;
                cursor = page.nextToken orelse break;
            }
            std.debug.print("{s}: {d} managed node groups\n", .{ name, count });
        }
        token = clusters.nextToken orelse break;
    }
}
