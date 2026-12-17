const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ssoadmin.listInstances(client, a, .{});
    std.debug.print("Instances: {d}\n", .{result.Instances.len});
}
