const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.xray.getSamplingRules(client, a, token);
        for (page.SamplingRuleRecords) |record| {
            const rule = record.SamplingRule;
            std.debug.print("{s} priority={d} rate={d} reservoir={d}\n", .{ rule.RuleName orelse "(unnamed)", rule.Priority, rule.FixedRate, rule.ReservoirSize });
        }
        token = page.NextToken orelse break;
    }
}
