const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var cursor: ?[]const u8 = null;
    while (true) {
        const page = try aws.sns.listTopics(client, a, cursor);
        for (page.arns) |topic| {
            std.debug.print("{s}\n", .{topic});
            var token: ?[]const u8 = null;
            while (true) {
                const subscriptions = try aws.sns.listSubscriptionsByTopic(client, a, topic, token);
                for (subscriptions.items) |item| std.debug.print("  {s} {s}\n", .{ item.protocol, item.arn });
                token = subscriptions.next_token orelse break;
            }
        }
        cursor = page.next_token orelse break;
    }
}
