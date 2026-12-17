const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const dashboard = try aws.cloudwatch.getDashboard(client, a, "zig-demo");
    std.debug.print("{s} {d} bytes\n", .{ dashboard.DashboardArn, dashboard.DashboardBody.len });
}
