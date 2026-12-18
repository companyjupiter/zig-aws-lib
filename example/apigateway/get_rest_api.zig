const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const gw = aws.apigateway;
    var position: ?[]const u8 = null;
    while (true) {
        const page = try gw.getRestApis(client, a, .{ .position = position });
        for (page.items) |item| {
            const detail = try gw.getRestApi(client, a, item.id);
            std.debug.print("{s} version={s}\n", .{ detail.name, detail.version orelse "unspecified" });
        }
        position = page.position orelse break;
    }
}
