const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.directconnect.createDirectConnectGateway(client, a, .{ .directConnectGatewayName = "zig-demo", .amazonSideAsn = 64512 });
    std.debug.print("Gateway {s} {s}\n", .{ result.directConnectGatewayId, result.directConnectGatewayState });
}
