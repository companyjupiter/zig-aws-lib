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
                const page = try gw.getRoutes(client, a, api.apiId, .{ .nextToken = cursor });
                for (page.items) |route| {
                    const target = route.target orelse {
                        std.debug.print("{s} {s}: no target\n", .{ api.name, route.routeKey });
                        continue;
                    };
                    const prefix = "integrations/";
                    if (!std.mem.startsWith(u8, target, prefix)) continue;
                    const detail = try gw.getIntegration(client, a, api.apiId, target[prefix.len..]);
                    std.debug.print("{s} {s} -> {s} {s} ({s})\n", .{ api.name, route.routeKey, detail.integrationId, detail.integrationType, detail.integrationMethod orelse "unspecified" });
                }
                cursor = page.nextToken orelse break;
            }
        }
        token = apis.nextToken orelse break;
    }
}
