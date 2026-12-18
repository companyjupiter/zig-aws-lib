const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const metadata = try aws.secretsmanager.describeSecret(client, a, "app/database");
    var owned = false;
    for (metadata.Tags) |tag| {
        if (std.mem.eql(u8, tag.Key, "owner") and tag.Value.len > 0) owned = true;
    }
    if (!owned) std.debug.print("Missing owner on {s}\n", .{metadata.Name});
    std.debug.print("Rotation enabled: {}\n", .{metadata.RotationEnabled orelse false});
}
