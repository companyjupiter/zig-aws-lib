const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.directconnect.describeDirectConnectGateways(client, a, .{});
    for (result.directConnectGateways) |gw| std.debug.print("{s} {s}\n", .{ gw.directConnectGatewayId, gw.directConnectGatewayState });
}
