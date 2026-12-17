const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.cloudwatch.deleteDashboards(client, a, &.{"zig-demo"});
    std.debug.print("Deleted zig-demo\n", .{});
}
