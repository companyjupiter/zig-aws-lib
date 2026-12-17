const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const id = "fs-0123456789abcdef0";
    var mount_marker: ?[]const u8 = null;
    while (true) {
        const mounts = try aws.efs.describeMountTargets(client, a, id, mount_marker);
        for (mounts.MountTargets) |mount| std.debug.print("  {s} {s} {s}\n", .{ mount.MountTargetId, mount.LifeCycleState, mount.IpAddress orelse "no IPv4 address" });
        mount_marker = mounts.NextMarker orelse break;
    }
}
