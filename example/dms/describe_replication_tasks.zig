const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.dms.describeReplicationTasks(client, a, .{});
    std.debug.print("ReplicationTasks: {d}\n", .{result.ReplicationTasks.len});
}
