const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cache = aws.elasticache;
    var marker: ?[]const u8 = null;
    while (true) {
        const groups = try cache.describeCacheParameterGroups(client, a, .{ .marker = marker });
        for (groups.items) |group| {
            var cursor: ?[]const u8 = null;
            var count: usize = 0;
            while (true) {
                const page = try cache.describeCacheParameters(client, a, .{ .group = group.name, .marker = cursor });
                for (page.items) |setting| {
                    if (setting.modifiable) count += 1;
                }
                cursor = page.marker orelse break;
            }
            std.debug.print("{s} ({s}): {d} modifiable parameters\n", .{ group.name, group.family, count });
        }
        marker = groups.marker orelse break;
    }
}
