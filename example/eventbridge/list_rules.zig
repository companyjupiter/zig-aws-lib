const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const events = aws.eventbridge;
    var cursor: ?[]const u8 = null;
    while (true) {
        const rules = try events.listRules(client, a, .{ .NamePrefix = "zig-demo-", .NextToken = cursor });
        for (rules.Rules) |rule| {
            var count: usize = 0;
            var next: ?[]const u8 = null;
            while (true) {
                const targets = try events.listTargetsByRule(client, a, .{ .Rule = rule.Name, .EventBusName = rule.EventBusName, .NextToken = next });
                count += targets.Targets.len;
                next = targets.NextToken orelse break;
            }
            std.debug.print("{s} {s} ({d} targets)\n", .{ rule.Name, rule.State, count });
        }
        cursor = rules.NextToken orelse break;
    }
}
