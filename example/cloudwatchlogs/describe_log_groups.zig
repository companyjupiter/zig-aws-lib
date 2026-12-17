const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const logs = aws.cloudwatchlogs;
    var cursor: ?[]const u8 = null;
    while (true) {
        const groups = try logs.describeLogGroups(client, a, .{ .logGroupNamePrefix = "zig-", .nextToken = cursor, .limit = 20 });
        for (groups.logGroups) |group| {
            if (group.retentionInDays) |days| std.debug.print("{s} {d} days\n", .{ group.logGroupName, days }) else std.debug.print("{s} never expires\n", .{group.logGroupName});
            var token: ?[]const u8 = null;
            while (true) {
                const streams = try logs.describeLogStreams(client, a, .{ .logGroupName = group.logGroupName, .nextToken = token });
                for (streams.logStreams) |stream| std.debug.print("  {s}\n", .{stream.logStreamName});
                token = streams.nextToken orelse break;
            }
        }
        cursor = groups.nextToken orelse break;
    }
}
