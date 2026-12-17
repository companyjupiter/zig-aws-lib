const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.redshiftserverless.listWorkgroups(client, a, .{});
    std.debug.print("workgroups: {d}\n", .{result.workgroups.len});
}
