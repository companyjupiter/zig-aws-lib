const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.cloudwatchlogs.describeLogStreams(client, a, .{ .logGroupName = "zig-demo", .logStreamNamePrefix = "jobs", .nextToken = token, .limit = 20 });
        for (page.logStreams) |stream| std.debug.print("{s}\n", .{stream.logStreamName});
        token = page.nextToken orelse break;
    }
}
