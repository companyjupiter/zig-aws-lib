const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.apigatewayv2.getRoutes(client, a, "abc123demo", .{ .nextToken = token });
        for (page.items) |route| std.debug.print("{s} {s}\n", .{ route.routeKey, route.target orelse "no integration" });
        token = page.nextToken orelse break;
    }
}
