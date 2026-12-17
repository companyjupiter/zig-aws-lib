const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const page = try aws.dynamodb.listBackups(client, a, .{ .TableName = "Example", .Limit = 1 });
    if (page.BackupSummaries.len == 0) {
        std.debug.print("No backups on this page\n", .{});
        return;
    }
    const backup = try aws.dynamodb.describeBackup(client, a, page.BackupSummaries[0].BackupArn);
    std.debug.print("{s} {s}\n", .{ backup.BackupName, backup.BackupStatus });
}
