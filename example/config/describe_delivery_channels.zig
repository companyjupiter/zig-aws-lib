const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const channels = try aws.config.describeDeliveryChannels(client, a, null);
    std.debug.print("{d} delivery channels\n", .{channels.len});
    for (channels) |channel| std.debug.print("{s} {s}\n", .{ channel.name, channel.s3BucketName });
}
