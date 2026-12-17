const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const limits = try aws.directoryservice.getDirectoryLimits(client, a);
    std.debug.print("Cloud directories {d}/{d}, Microsoft AD {d}/{d}, connected {d}/{d}\n", .{ limits.CloudOnlyDirectoriesCurrentCount, limits.CloudOnlyDirectoriesLimit, limits.CloudOnlyMicrosoftADCurrentCount, limits.CloudOnlyMicrosoftADLimit, limits.ConnectedDirectoriesCurrentCount, limits.ConnectedDirectoriesLimit });
}
