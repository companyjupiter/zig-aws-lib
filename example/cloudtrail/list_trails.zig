const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cloudtrail.listTrails(client, a, null);
    std.debug.print("Trails: {d}\n", .{result.Trails.len});
}
