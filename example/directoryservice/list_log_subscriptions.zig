const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.directoryservice.listLogSubscriptions(client, a, .{ .Limit = 20, .NextToken = token });
        for (page.LogSubscriptions) |item| std.debug.print("{s} {s}\n", .{ item.DirectoryId, item.LogGroupName });
        token = page.NextToken orelse break;
    }
}
