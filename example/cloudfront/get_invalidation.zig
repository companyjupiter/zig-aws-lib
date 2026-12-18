const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cf = aws.cloudfront;
    var marker: ?[]const u8 = null;
    while (true) {
        const distributions = try cf.listDistributions(client, a, .{ .marker = marker });
        for (distributions.items) |dist| {
            const latest = try cf.listInvalidations(client, a, dist.id, .{ .max_items = 1 });
            if (latest.items.len == 0) continue;
            const detail = try cf.getInvalidation(client, a, dist.id, latest.items[0].id);
            std.debug.print("{s} {s}: {s}, {d} paths\n", .{ dist.domain, detail.summary.id, detail.summary.status, detail.paths.len });
        }
        marker = distributions.next_marker orelse break;
    }
}
