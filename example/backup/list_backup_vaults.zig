const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const backup = aws.backup;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try backup.listBackupVaults(client, a, .{ .nextToken = token });
        for (page.BackupVaultList) |vault| {
            const info = try backup.describeBackupVault(client, a, vault.BackupVaultName);
            std.debug.print("{s} recovery points={?} locked={?}\n", .{ info.BackupVaultName, info.NumberOfRecoveryPoints, info.Locked });
        }
        token = page.NextToken orelse break;
    }
}
