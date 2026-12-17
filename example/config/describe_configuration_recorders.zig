const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const config = aws.config;
    const recorders = try config.describeConfigurationRecorders(client, a, null);
    const statuses = try config.describeConfigurationRecorderStatus(client, a, null);
    const channels = try config.describeDeliveryChannels(client, a, null);
    std.debug.print("{d} recorders, {d} delivery channels\n", .{ recorders.len, channels.len });
    for (recorders) |recorder| {
        for (statuses) |status| {
            if (!std.mem.eql(u8, recorder.name, status.name)) continue;
            std.debug.print("{s} recording={} last status={s}\n", .{ recorder.name, status.recording, status.lastStatus orelse "unknown" });
            break;
        } else std.debug.print("{s} status unavailable\n", .{recorder.name});
    }
    for (channels) |channel| std.debug.print("{s} delivers to {s}\n", .{ channel.name, channel.s3BucketName });
}
