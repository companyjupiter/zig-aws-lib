const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const sqs = aws.sqs;
    const dlq = try sqs.getQueueUrl(client, a, "zig-dlq");
    var token: ?[]const u8 = null;
    var total: usize = 0;
    while (true) {
        const page = try sqs.listDeadLetterSourceQueues(client, a, .{ .QueueUrl = dlq, .NextToken = token, .MaxResults = 100 });
        for (page.QueueUrls) |source| std.debug.print("{s} -> {s}\n", .{ source, dlq });
        total += page.QueueUrls.len;
        token = page.NextToken orelse break;
    }
    std.debug.print("{d} source queues\n", .{total});
}
