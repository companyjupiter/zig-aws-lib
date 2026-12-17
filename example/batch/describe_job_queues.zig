const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var states = std.StringHashMapUnmanaged([]const u8).empty;
    defer states.deinit(a);
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.batch.describeComputeEnvironments(client, a, .{ .nextToken = token });
        for (page.computeEnvironments) |env| try states.put(a, env.computeEnvironmentArn, env.status orelse "unknown");
        token = page.nextToken orelse break;
    }
    var cursor: ?[]const u8 = null;
    while (true) {
        const page = try aws.batch.describeJobQueues(client, a, .{ .nextToken = cursor });
        for (page.jobQueues) |queue| {
            std.debug.print("{s} {s} priority={d}\n", .{ queue.jobQueueName, queue.state, queue.priority });
            for (queue.computeEnvironmentOrder) |entry| std.debug.print("  {d} {s} {s}\n", .{ entry.order, entry.computeEnvironment, states.get(entry.computeEnvironment) orelse "unresolved" });
        }
        cursor = page.nextToken orelse break;
    }
}
