const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const gw = aws.apigatewayv2;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try gw.getApis(client, a, .{ .nextToken = token });
        for (page.items) |api| {
            std.debug.print("{s} ({s}) {s}\n", .{ api.name, api.protocolType, api.apiId });
            var route_token: ?[]const u8 = null;
            while (true) {
                const routes = try gw.getRoutes(client, a, api.apiId, .{ .nextToken = route_token });
                for (routes.items) |route| std.debug.print("  Route {s}\n", .{route.routeKey});
                route_token = routes.nextToken orelse break;
            }
            var stage_token: ?[]const u8 = null;
            while (true) {
                const stages = try gw.getStages(client, a, api.apiId, .{ .nextToken = stage_token });
                for (stages.items) |stage| std.debug.print("  Stage {s} ({s})\n", .{ stage.stageName, stage.deploymentId orelse "no deployment ID" });
                stage_token = stages.nextToken orelse break;
            }
        }
        token = page.nextToken orelse break;
    }
}
