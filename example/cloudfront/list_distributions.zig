const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cf = aws.cloudfront;
    var names = std.StringHashMapUnmanaged([]const u8).empty;
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try cf.listDistributions(client, a, .{ .marker = marker });
        for (page.items) |item| {
            const name = if (item.default_cache_policy_id) |id| blk: {
                if (names.get(id)) |cached| break :blk cached;
                const policy = try cf.getCachePolicy(client, a, id);
                try names.put(a, id, policy.name);
                break :blk policy.name;
            } else "legacy settings";
            std.debug.print("{s} {s} {s}\n", .{ item.id, item.status, name });
        }
        marker = page.next_marker orelse break;
    }
}
