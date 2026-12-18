const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.eventbridge.listEventBuses(client, a, .{ .NextToken = token });
        for (page.EventBuses) |bus| std.debug.print("{s} {s}\n", .{ bus.Name, bus.Arn });
        token = page.NextToken orelse break;
    }
}
