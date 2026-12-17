const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.cloudwatch.describeAlarms(client, a, .{ .AlarmNamePrefix = "zig-demo-", .MaxRecords = 20, .NextToken = token });
        for (page.MetricAlarms) |alarm| std.debug.print("{s} {s}\n", .{ alarm.AlarmName, alarm.StateValue });
        token = page.NextToken orelse break;
    }
}
