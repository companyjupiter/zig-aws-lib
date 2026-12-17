const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecs.deleteCluster(client, a, "zig-demo");
    std.debug.print("clusterName: {s}\n", .{result.clusterName});
}
