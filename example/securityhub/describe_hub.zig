const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const hub = try aws.securityhub.describeHub(client, a);
    std.debug.print("{s} finding generator={s}\n", .{ hub.HubArn, hub.ControlFindingGenerator orelse "unknown" });
    if (hub.AutoEnableControls) |enabled| std.debug.print("Automatically enable new controls: {}\n", .{enabled});
}
