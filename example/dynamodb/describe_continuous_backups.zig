const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const db = aws.dynamodb;
    const table = try db.describeTable(client, a, "Example");
    const ttl = try db.describeTimeToLive(client, a, table.TableName);
    const backups = try db.describeContinuousBackups(client, a, table.TableName);
    const recovery = if (backups.PointInTimeRecoveryDescription) |info| info.PointInTimeRecoveryStatus else "unknown";
    std.debug.print("{s}: TTL {s}, backups {s}, point-in-time recovery {s}\n", .{ table.TableName, ttl.TimeToLiveStatus, backups.ContinuousBackupsStatus, recovery });
}
