const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ecs.listClusters(client, a, .{});
    for (result.clusterArns) |item| std.debug.print("{s}\n", .{item});
}
