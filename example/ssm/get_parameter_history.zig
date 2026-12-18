const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "/zig-demo/feature-flag";
    var options = aws.ssm.InventoryOptions{};
    var latest: i64 = 0;
    while (true) {
        const page = try aws.ssm.getParameterHistory(client, a, name, options);
        for (page.Parameters) |row| {
            latest = @max(latest, row.Version);
            std.debug.print("{s} v{d} modified at {d} (Unix seconds), {d} labels\n", .{ row.Name, row.Version, row.LastModifiedDate, row.Labels.len });
        }
        options.NextToken = page.NextToken orelse break;
    }
    if (latest == 0) return error.NoHistory;
    std.debug.print("Latest version: {d}\n", .{latest});
}
