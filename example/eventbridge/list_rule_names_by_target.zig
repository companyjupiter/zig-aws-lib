const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const events = aws.eventbridge;
    const url = try aws.sqs.getQueueUrl(client, a, "zig-subscriptions");
    const attrs = try aws.sqs.getQueueAttributes(client, a, url, &.{"QueueArn"});
    const arn = attrs.map.get("QueueArn") orelse return error.MissingQueueArn;
    var token: ?[]const u8 = null;
    var count: usize = 0;
    while (true) {
        const buses = try events.listEventBuses(client, a, .{ .NextToken = token });
        for (buses.EventBuses) |bus| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try events.listRuleNamesByTarget(client, a, .{ .TargetArn = arn, .EventBusName = bus.Name, .NextToken = cursor });
                for (page.RuleNames) |name| std.debug.print("{s}/{s} -> {s}\n", .{ bus.Name, name, arn });
                count += page.RuleNames.len;
                cursor = page.NextToken orelse break;
            }
        }
        token = buses.NextToken orelse break;
    }
    std.debug.print("{d} matching rules\n", .{count});
}
