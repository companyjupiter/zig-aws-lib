const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.backup.listRecoveryPointsByBackupVault(client, a, "zig-demo", .{ .nextToken = token });
        for (page.RecoveryPoints) |point| std.debug.print("{s} {s} {s}\n", .{ point.ResourceArn, point.RecoveryPointArn, point.Status });
        token = page.NextToken orelse break;
    }
}
