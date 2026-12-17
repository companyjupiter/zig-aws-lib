const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const kms = aws.kms;
    const alias = "alias/zig-demo";
    const key = try kms.describeKey(client, a, alias);
    const status = try kms.getKeyRotationStatus(client, a, key.Arn);
    std.debug.print("{s}: state={s}, automatic rotation={}\n", .{ alias, key.KeyState, status.KeyRotationEnabled });
    if (status.RotationPeriodInDays) |days| std.debug.print("Period: {d} days\n", .{days});
    if (status.NextRotationDate) |date| std.debug.print("Next rotation (Unix seconds): {d}\n", .{date});
}
