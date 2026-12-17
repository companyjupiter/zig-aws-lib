const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "zig-demo";
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.lambda.listVersionsByFunction(client, a, name, .{ .Marker = marker });
        for (page.Versions) |version| std.debug.print("{s} {s}\n", .{ version.FunctionName, version.Version orelse "unknown" });
        marker = page.NextMarker orelse break;
    }
}
