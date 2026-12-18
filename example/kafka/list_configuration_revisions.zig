const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const kafka = aws.kafka;
    var cursor: ?[]const u8 = null;
    while (true) {
        const configs = try kafka.listConfigurations(client, a, .{ .nextToken = cursor });
        for (configs.configurations) |config| {
            var token: ?[]const u8 = null;
            while (true) {
                const page = try kafka.listConfigurationRevisions(client, a, config.arn, .{ .nextToken = token });
                for (page.revisions) |row| std.debug.print("{s} revision {d} created {s}\n", .{ config.name, row.revision, row.creationTime orelse "unknown" });
                token = page.nextToken orelse break;
            }
        }
        cursor = configs.nextToken orelse break;
    }
}
