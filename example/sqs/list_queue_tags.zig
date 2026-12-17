const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.sqs.listQueues(client, a, .{ .NextToken = token });
        for (page.QueueUrls) |url| {
            const tags = try aws.sqs.listQueueTags(client, a, url);
            std.debug.print("{s} team={s}\n", .{ url, tags.map.get("team") orelse "(unset)" });
        }
        token = page.NextToken orelse break;
    }
}
