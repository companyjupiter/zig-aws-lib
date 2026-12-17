const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const metadata = try aws.secretsmanager.describeSecret(client, a, "app/database");
    std.debug.print("Rotation enabled: {}\n", .{metadata.RotationEnabled orelse false});
}
