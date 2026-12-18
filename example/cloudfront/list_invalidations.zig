const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cf = aws.cloudfront;
    var marker: ?[]const u8 = null;
    while (true) {
        const distributions = try cf.listDistributions(client, a, .{ .marker = marker });
        for (distributions.items) |dist| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try cf.listInvalidations(client, a, dist.id, .{ .marker = cursor });
                for (page.items) |item| std.debug.print("{s} {s} {s} {s}\n", .{ dist.id, item.id, item.status, item.created_at });
                cursor = page.next_marker orelse break;
            }
        }
        marker = distributions.next_marker orelse break;
    }
}
