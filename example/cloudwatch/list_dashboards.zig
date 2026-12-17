const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var cursor: ?[]const u8 = null;
    while (true) {
        const page = try aws.cloudwatch.listDashboards(client, a, null, cursor);
        for (page.DashboardEntries) |entry| {
            const dashboard = try aws.cloudwatch.getDashboard(client, a, entry.DashboardName);
            const body = try std.json.parseFromSliceLeaky(struct { widgets: []const std.json.Value }, a, dashboard.DashboardBody, .{ .ignore_unknown_fields = true });
            std.debug.print("{s}: {d} widgets\n", .{ dashboard.DashboardName, body.widgets.len });
        }
        cursor = page.NextToken orelse break;
    }
}
