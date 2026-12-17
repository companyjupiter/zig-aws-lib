const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const instances = try aws.rds.describeDBInstances(client, a, .{ .marker = marker });
        for (instances.items) |instance| {
            var next: ?[]const u8 = null;
            var count: usize = 0;
            while (true) {
                const snapshots = try aws.rds.describeDBSnapshots(client, a, .{ .instance_id = instance.id, .marker = next });
                count += snapshots.items.len;
                next = snapshots.marker orelse break;
            }
            std.debug.print("{s} ({s}, {s}) has {d} instance snapshots\n", .{ instance.id, instance.engine, instance.status, count });
        }
        marker = instances.marker orelse break;
    }
}
