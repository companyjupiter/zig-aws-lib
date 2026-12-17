//! Manage Direct Connect gateways and inspect locations, connections and virtual interfaces.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const CreateOptions = struct { directConnectGatewayName: S, amazonSideAsn: ?u32 = null };
pub const Gateway = struct { directConnectGatewayId: S, directConnectGatewayName: S, amazonSideAsn: u32, directConnectGatewayState: S };
const Response = struct { directConnectGateway: Gateway };
pub const GatewayOptions = struct { directConnectGatewayId: ?S = null, maxResults: ?u32 = null, nextToken: ?S = null };
pub const Gateways = struct { directConnectGateways: []const Gateway, nextToken: ?S = null };
pub const Locations = struct { locations: []const struct { locationCode: S, locationName: S, region: ?S = null, availablePortSpeeds: []const S = &.{} } };
pub const ConnectionOptions = struct { connectionId: ?S = null, maxResults: ?u32 = null, nextToken: ?S = null };
pub const Connections = struct { connections: []const struct { connectionId: S, connectionName: ?S = null, connectionState: ?S = null, location: ?S = null, bandwidth: ?S = null }, nextToken: ?S = null };
pub const InterfaceOptions = struct { connectionId: ?S = null, virtualInterfaceId: ?S = null, maxResults: ?u32 = null, nextToken: ?S = null };
pub const Interfaces = struct { virtualInterfaces: []const struct { virtualInterfaceId: S, connectionId: ?S = null, virtualInterfaceName: ?S = null, virtualInterfaceState: ?S = null, vlan: ?u32 = null }, nextToken: ?S = null };
fn validateAsn(asn: u32) !void {
    if (asn >= 64512 and asn <= 65534) return;
    if (asn >= 4200000000 and asn <= 4294967294) return;
    return error.InvalidAmazonSideAsn;
}
// An empty tuple serializes as an array. DescribeLocations requires an object.
const location_request = struct {}{};
test "Direct Connect location request encodes an empty object" {
    const body = try @import("../../protocol/json.zig").encode(std.testing.allocator, location_request);
    defer std.testing.allocator.free(body);
    try std.testing.expectEqualStrings("{}", body);
}

test "Direct Connect private ASN ranges include their boundaries" {
    for ([_]u32{ 64512, 65534, 4200000000, 4294967294 }) |asn| try validateAsn(asn);
    for ([_]u32{ 64511, 65535, 4199999999, 4294967295 }) |asn| try std.testing.expectError(error.InvalidAmazonSideAsn, validateAsn(asn));
}

pub fn createDirectConnectGateway(c: *Client, a: A, input: CreateOptions) !Gateway {
    if (input.amazonSideAsn) |asn| try validateAsn(asn);
    const r = try c.json(a, .CreateDirectConnectGateway, input, Response);
    return r.directConnectGateway;
}

pub fn describeDirectConnectGateways(c: *Client, a: A, options: GatewayOptions) !Gateways {
    return c.json(a, .DescribeDirectConnectGateways, options, Gateways);
}

pub fn deleteDirectConnectGateway(c: *Client, a: A, id: S) !Gateway {
    const r = try c.json(a, .DeleteDirectConnectGateway, .{ .directConnectGatewayId = id }, Response);
    return r.directConnectGateway;
}

pub fn describeLocations(c: *Client, a: A) !Locations {
    return c.json(a, .DescribeLocations, location_request, Locations);
}

pub fn describeConnections(c: *Client, a: A, options: ConnectionOptions) !Connections {
    return c.json(a, .DescribeConnections, options, Connections);
}

pub fn describeVirtualInterfaces(c: *Client, a: A, options: InterfaceOptions) !Interfaces {
    return c.json(a, .DescribeVirtualInterfaces, options, Interfaces);
}
