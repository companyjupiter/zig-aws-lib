const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const clusters = try aws.ecs.listClusters(client, a, .{ .nextToken = token });
        for (clusters.clusterArns) |cluster| {
            var cursor: ?[]const u8 = null;
            var count: usize = 0;
            while (true) {
                const tasks = try aws.ecs.listTasks(client, a, cluster, .{ .nextToken = cursor });
                count += tasks.taskArns.len;
                cursor = tasks.nextToken orelse break;
            }
            std.debug.print("{s}: {d} tasks with desired status RUNNING\n", .{ cluster, count });
            var next: ?[]const u8 = null;
            while (true) {
                const page = try aws.ecs.listServices(client, a, cluster, .{ .maxResults = 10, .nextToken = next });
                if (page.serviceArns.len > 0) {
                    const batch = try aws.ecs.describeServices(client, a, cluster, page.serviceArns);
                    for (batch.failures) |failure| std.debug.print("Lookup failed for {s}: {s}\n", .{ failure.arn orelse "unknown", failure.reason orelse "unknown" });
                    for (batch.services) |service| std.debug.print("{s} {s} running={d} desired={d} pending={d}\n", .{ service.serviceName, service.status, service.runningCount, service.desiredCount, service.pendingCount });
                }
                next = page.nextToken orelse break;
            }
        }
        token = clusters.nextToken orelse break;
    }
}
