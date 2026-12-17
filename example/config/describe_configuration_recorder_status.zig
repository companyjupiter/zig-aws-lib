const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const statuses = try aws.config.describeConfigurationRecorderStatus(client, a, null);
    for (statuses) |status| std.debug.print("{s} recording={} last error={s}\n", .{ status.name, status.recording, status.lastErrorCode orelse "none" });
}
