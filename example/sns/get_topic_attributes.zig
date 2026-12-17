const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const topics = try aws.sns.listTopics(client, a, token);
        for (topics.arns) |arn| {
            const attrs = try aws.sns.getTopicAttributes(client, a, arn);
            std.debug.print("{s} confirmed={s} pending={s}\n", .{ arn, attrs.get("SubscriptionsConfirmed") orelse "unknown", attrs.get("SubscriptionsPending") orelse "unknown" });
            var cursor: ?[]const u8 = null;
            while (true) {
                const subscriptions = try aws.sns.listSubscriptionsByTopic(client, a, arn, cursor);
                for (subscriptions.items) |sub| {
                    if (!std.mem.startsWith(u8, sub.arn, "arn:")) {
                        std.debug.print("  {s} {s}\n", .{ sub.protocol, sub.arn });
                        continue;
                    }
                    const settings = try aws.sns.getSubscriptionAttributes(client, a, sub.arn);
                    std.debug.print("  {s} pending={s} raw={s}\n", .{ sub.protocol, settings.get("PendingConfirmation") orelse "unknown", settings.get("RawMessageDelivery") orelse "unset" });
                }
                cursor = subscriptions.next_token orelse break;
            }
        }
        token = topics.next_token orelse break;
    }
}
