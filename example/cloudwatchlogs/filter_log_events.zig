const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const logs = aws.cloudwatchlogs;
    var query = logs.EventFilter{ .logGroupName = "zig-demo", .filterPattern = "ERROR", .limit = 100 };
    var total: usize = 0;
    while (true) {
        const page = try logs.filterLogEvents(client, a, query);
        total += page.events.len;
        std.debug.print("Page matches: {d}\n", .{page.events.len});
        query.nextToken = page.nextToken orelse break;
    }
    std.debug.print("{s}: {d} ERROR events\n", .{ query.logGroupName, total });
}
