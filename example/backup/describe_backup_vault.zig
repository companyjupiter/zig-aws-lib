const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.backup.describeBackupVault(client, a, "zig-demo");
    std.debug.print("{s} encryption key {s}\n", .{ info.BackupVaultArn, info.EncryptionKeyArn orelse "unknown" });
}
