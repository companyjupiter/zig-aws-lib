const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.opensearch.listVersions(client, a, .{ .nextToken = token });
        for (page.Versions) |version| std.debug.print("{s}\n", .{version});
        token = page.NextToken orelse break;
    }
}
