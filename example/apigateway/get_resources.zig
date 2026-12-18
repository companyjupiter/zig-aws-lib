const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const gw = aws.apigateway;
    var position: ?[]const u8 = null;
    while (true) {
        const page = try gw.getRestApis(client, a, .{ .position = position });
        for (page.items) |item| {
            var cursor: ?[]const u8 = null;
            var total: usize = 0;
            while (true) {
                const resources = try gw.getResources(client, a, item.id, .{ .position = cursor });
                for (resources.items) |resource| std.debug.print("{s} {s} {s}\n", .{ item.name, resource.id, resource.path });
                total += resources.items.len;
                cursor = resources.position orelse break;
            }
            std.debug.print("{s}: {d} resources\n", .{ item.name, total });
        }
        position = page.position orelse break;
    }
}
