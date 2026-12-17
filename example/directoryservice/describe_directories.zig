const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ds = aws.directoryservice;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try ds.describeDirectories(client, a, .{ .NextToken = token, .Limit = 20 });
        for (page.DirectoryDescriptions) |directory| {
            var count: usize = 0;
            var cursor: ?[]const u8 = null;
            while (true) {
                const logs = try ds.listLogSubscriptions(client, a, .{ .DirectoryId = directory.DirectoryId, .NextToken = cursor });
                count += logs.LogSubscriptions.len;
                cursor = logs.NextToken orelse break;
            }
            std.debug.print("{s} {s} ({d} log subscriptions)\n", .{ directory.DirectoryId, directory.Name, count });
        }
        token = page.NextToken orelse break;
    }
}
