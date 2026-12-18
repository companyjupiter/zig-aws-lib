const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const kafka = aws.kafka;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try kafka.listConfigurations(client, a, .{ .nextToken = token });
        for (page.configurations) |item| {
            std.debug.print("{s}: {s} {s}\n", .{ item.name, item.state, item.arn });
        }
        token = page.nextToken orelse break;
    }
}
