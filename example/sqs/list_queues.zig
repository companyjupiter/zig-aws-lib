const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.sqs.listQueues(client, a, .{ .QueueNamePrefix = "jobs", .MaxResults = 10, .NextToken = token });
        for (page.QueueUrls) |url| std.debug.print("{s}\n", .{url});
        token = page.NextToken orelse break;
    }
}
