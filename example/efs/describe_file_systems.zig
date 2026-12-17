const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.efs.describeFileSystems(client, a, marker);
        for (page.FileSystems) |fs| {
            const id = fs.FileSystemId;
            std.debug.print("{s} {s} {d} bytes\n", .{ id, fs.LifeCycleState, fs.SizeInBytes.Value });
            var mount_marker: ?[]const u8 = null;
            while (true) {
                const mounts = try aws.efs.describeMountTargets(client, a, id, mount_marker);
                for (mounts.MountTargets) |mount| std.debug.print("  {s} {s} {s}\n", .{ mount.MountTargetId, mount.LifeCycleState, mount.IpAddress orelse "no IPv4 address" });
                mount_marker = mounts.NextMarker orelse break;
            }
            var point_token: ?[]const u8 = null;
            while (true) {
                const points = try aws.efs.describeAccessPoints(client, a, id, point_token);
                for (points.AccessPoints) |point| std.debug.print("  {s} {s}\n", .{ point.AccessPointId, point.LifeCycleState });
                point_token = points.NextToken orelse break;
            }
        }
        marker = page.NextMarker orelse break;
    }
}
