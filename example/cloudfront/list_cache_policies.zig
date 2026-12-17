const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.cloudfront.listCachePolicies(client, a, .{ .marker = marker, .kind = .managed });
        for (page.items) |item| std.debug.print("{s} {s}\n", .{ item.id, item.name });
        marker = page.next_marker orelse break;
    }
}
