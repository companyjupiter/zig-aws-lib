const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "zig-demo";
    var cursor: ?[]const u8 = null;
    var count: usize = 0;
    while (true) {
        const page = try aws.rds.describeDBParameters(client, a, .{ .group = name, .source = .user, .marker = cursor });
        for (page.items) |parameter| std.debug.print("  {s} {s}\n", .{ parameter.name, parameter.apply_type orelse "unknown" });
        count += page.items.len;
        cursor = page.marker orelse break;
    }
    std.debug.print("{s}: {d} user parameters\n", .{ name, count });
}
