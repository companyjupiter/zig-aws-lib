const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const kafka = aws.kafka;
    var cursor: ?[]const u8 = null;
    while (true) {
        const configs = try kafka.listConfigurations(client, a, .{ .nextToken = cursor });
        for (configs.configurations) |config| {
            const detail = try kafka.describeConfigurationRevision(client, a, config.arn, config.latestRevision.revision);
            const bytes = try std.base64.standard.Decoder.calcSizeForSlice(detail.serverProperties);
            std.debug.print("{s} revision {d}: {d} bytes of broker settings\n", .{ config.name, detail.revision, bytes });
        }
        cursor = configs.nextToken orelse break;
    }
}
