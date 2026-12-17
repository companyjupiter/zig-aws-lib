const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecs.describeClusters(client, a, &.{"zig-demo"});
    std.debug.print("clusters: {d}\n", .{result.clusters.len});
}
