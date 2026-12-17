const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const kms = aws.kms;
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try kms.listKeys(client, a, .{ .Marker = marker });
        for (page.Keys) |key| {
            const info = try kms.describeKey(client, a, key.KeyId);
            std.debug.print("{s} {s} {s}\n", .{ info.KeyId, info.KeyState, info.KeyUsage });
            var cursor: ?[]const u8 = null;
            while (true) {
                const aliases = try kms.listAliases(client, a, info.KeyId, .{ .Marker = cursor });
                for (aliases.Aliases) |entry| std.debug.print("  {s}\n", .{entry.AliasName});
                if (!aliases.Truncated) break;
                cursor = aliases.NextMarker;
            }
        }
        if (!page.Truncated) break;
        marker = page.NextMarker;
    }
}
