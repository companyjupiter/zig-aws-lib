const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const gw = aws.apigateway;
    var position: ?[]const u8 = null;
    while (true) {
        const page = try gw.getRestApis(client, a, .{ .position = position });
        for (page.items) |item| {
            std.debug.print("{s}: {s}\n", .{ item.id, item.name });
        }
        position = page.position orelse break;
    }
}
