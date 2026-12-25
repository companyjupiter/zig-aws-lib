const std = @import("std");
const aws = @import("aws");

/// Waits for an on-demand DynamoDB backup. Any call that reports a state can be used the same way.
fn backupStatus(arn: []const u8, client: *aws.Client, a: std.mem.Allocator) !aws.wait.Status {
    const backup = try aws.dynamodb.describeBackup(client, a, arn);
    if (std.mem.eql(u8, backup.BackupStatus, "AVAILABLE")) return .ready;
    if (std.mem.eql(u8, backup.BackupStatus, "DELETED")) return .failed;
    return .waiting;
}

pub fn run(client: *aws.Client, _: std.mem.Allocator) !void {
    const arn: []const u8 = "arn:aws:dynamodb:us-east-1:123456789012:table/Example/backup/01489602797149-73d8d5bc";
    try aws.wait.until(client, .{ .max_wait_ms = 10 * 60_000 }, arn, backupStatus);
    std.debug.print("Backup is available\n", .{});
}
