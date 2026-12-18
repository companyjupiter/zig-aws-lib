const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const gw = aws.apigatewayv2;
    var token: ?[]const u8 = null;
    while (true) {
        const apis = try gw.getApis(client, a, .{ .nextToken = token });
        for (apis.items) |api| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try gw.getIntegrations(client, a, api.apiId, .{ .nextToken = cursor });
                for (page.items) |item| std.debug.print("{s} {s} {s}\n", .{ api.name, item.integrationId, item.integrationType });
                cursor = page.nextToken orelse break;
            }
        }
        token = apis.nextToken orelse break;
    }
}
