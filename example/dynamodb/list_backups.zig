const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const db = aws.dynamodb;
    var cursor: ?[]const u8 = null;
    while (true) {
        const page = try db.listBackups(client, a, .{ .TableName = "Example", .ExclusiveStartBackupArn = cursor });
        for (page.BackupSummaries) |entry| {
            const detail = try db.describeBackup(client, a, entry.BackupArn);
            std.debug.print("{s} {s} bytes={?}\n", .{ detail.BackupName, detail.BackupStatus, detail.BackupSizeBytes });
        }
        cursor = page.LastEvaluatedBackupArn orelse break;
    }
}
