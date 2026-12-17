const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const arn = "arn:aws:sns:us-east-1:123456789012:zig-demo";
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
