const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.rds.describeDBSnapshots(client, a, .{ .marker = marker });
        for (page.items) |snapshot| std.debug.print("{s} {s} {s}\n", .{ snapshot.instance_id, snapshot.id, snapshot.status });
        marker = page.marker orelse break;
    }
}
