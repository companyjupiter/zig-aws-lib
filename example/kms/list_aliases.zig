const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.kms.listAliases(client, a, null, .{ .Marker = marker });
        for (page.Aliases) |entry| std.debug.print("{s} {s}\n", .{ entry.AliasName, entry.TargetKeyId orelse "unassigned" });
        if (!page.Truncated) break;
        marker = page.NextMarker;
    }
}
