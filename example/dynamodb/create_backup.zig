const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Storage charges can apply until the backup is removed.
    const backup = try aws.dynamodb.createBackup(client, a, "Example", "zig-snapshot");
    std.debug.print("{s} {s}\n", .{ backup.BackupArn, backup.BackupStatus });
}
