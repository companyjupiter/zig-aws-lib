const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.dms.describeReplicationInstances(client, a, .{});
    std.debug.print("ReplicationInstances: {d}\n", .{result.ReplicationInstances.len});
}
