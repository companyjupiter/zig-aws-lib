const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cluster = "zig-app";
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
