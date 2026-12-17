const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "zig-demo";
    var releases = std.StringHashMapUnmanaged([]const u8).empty;
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.lambda.listVersionsByFunction(client, a, name, .{ .Marker = marker });
        for (page.Versions) |item| {
            const version = item.Version orelse continue;
            try releases.put(a, version, item.Runtime orelse "custom");
        }
        marker = page.NextMarker orelse break;
    }
    var cursor: ?[]const u8 = null;
    while (true) {
        const page = try aws.lambda.listAliases(client, a, name, .{ .Marker = cursor });
        for (page.Aliases) |alias| std.debug.print("{s} -> {s} ({s})\n", .{ alias.Name, alias.FunctionVersion, releases.get(alias.FunctionVersion) orelse "unlisted" });
        cursor = page.NextMarker orelse break;
    }
}
