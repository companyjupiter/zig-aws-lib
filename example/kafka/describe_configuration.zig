const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const kafka = aws.kafka;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try kafka.listConfigurations(client, a, .{ .nextToken = token });
        for (page.configurations) |item| {
            const detail = try kafka.describeConfiguration(client, a, item.arn);
            std.debug.print("{s} revision {d}: {s}\n", .{ detail.name, detail.latestRevision.revision, detail.state });
            for (detail.kafkaVersions) |version| std.debug.print("  Kafka {s}\n", .{version});
        }
        token = page.nextToken orelse break;
    }
}
