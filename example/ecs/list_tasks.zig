const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cluster = "zig-app";
    var cursor: ?[]const u8 = null;
    var count: usize = 0;
    while (true) {
        const tasks = try aws.ecs.listTasks(client, a, cluster, .{ .nextToken = cursor });
        count += tasks.taskArns.len;
        cursor = tasks.nextToken orelse break;
    }
    std.debug.print("{s}: {d} tasks with desired status RUNNING\n", .{ cluster, count });
}
