const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Items with expired numeric Unix timestamps (seconds) can be deleted.
    const table = "Example";
    const current = try aws.dynamodb.describeTimeToLive(client, a, table);
    if (!std.mem.eql(u8, current.TimeToLiveStatus, "DISABLED")) {
        std.debug.print("No changes. TTL is {s}\n", .{current.TimeToLiveStatus});
        return;
    }
    const accepted = try aws.dynamodb.updateTimeToLive(client, a, table, .{ .Enabled = true, .AttributeName = "expiresAt" });
    std.debug.print("Requested TTL on {s}, enabled={}\n", .{ accepted.AttributeName, accepted.Enabled });
}
