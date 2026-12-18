const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.redshift.describeClusterParameterGroups(client, a, .{ .marker = marker });
        for (page.items) |item| {
            std.debug.print("{s}: {s}\n", .{ item.name, item.family });
        }
        marker = page.marker orelse break;
    }
}
