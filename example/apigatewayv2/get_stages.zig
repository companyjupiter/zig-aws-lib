const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.apigatewayv2.getStages(client, a, "abc123demo", .{ .nextToken = token });
        for (page.items) |stage| std.debug.print("{s} {s}\n", .{ stage.stageName, stage.deploymentId orelse "no deployment ID" });
        token = page.nextToken orelse break;
    }
}
