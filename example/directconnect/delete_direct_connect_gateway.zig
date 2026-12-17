const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.directconnect.deleteDirectConnectGateway(client, a, "00000000-0000-0000-0000-000000000001");
    std.debug.print("Gateway {s} {s}\n", .{ result.directConnectGatewayId, result.directConnectGatewayState });
}
