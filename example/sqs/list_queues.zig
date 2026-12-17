const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const page = try aws.sqs.listQueues(client, a, .{ .QueueNamePrefix = "jobs", .MaxResults = 10 });
    for (page.QueueUrls) |url| std.debug.print("{s}\n", .{url});
    if (page.NextToken) |token| {
        _ = try aws.sqs.listQueues(client, a, .{ .QueueNamePrefix = "jobs", .MaxResults = 10, .NextToken = token });
    }
}
