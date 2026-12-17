const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const db = "zig_catalog";
    const name = "orders";
    var cursor: ?[]const u8 = null;
    var count: usize = 0;
    while (true) {
        const page = try aws.glue.getPartitions(client, a, db, name, .{ .NextToken = cursor });
        count += page.Partitions.len;
        cursor = page.NextToken orelse break;
    }
    std.debug.print("{s}.{s}: {d} partitions\n", .{ db, name, count });
}
