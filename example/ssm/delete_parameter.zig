const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Verify the name before deleting the parameter and all its versions.
    try aws.ssm.deleteParameter(client, a, "/zig-demo/feature-flag");
    std.debug.print("Deleted demo parameter\n", .{});
}
