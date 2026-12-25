//! DescribeInstances returns one page at a time so callers can release its XML arena.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const q = @import("../../protocol/query.zig");
const wait = @import("../../core/wait.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;

pub const Instance = struct {
    id: S,
    state: S,
    instance_type: ?S,
    name: ?S,
    owner: ?S,
    private_ip: ?S,
    public_ip: ?S,
};
pub const Page = struct { instances: []const Instance, next_token: ?S };
pub const Options = struct { next_token: ?S = null, max_results: u16 = 100 };

pub fn describeInstances(c: *Client, a: Allocator, options: Options) !Page {
    if (options.max_results < 5 or options.max_results > 1000) return error.InvalidPageSize;
    const root = try q.send(c, a, .DescribeInstances, &.{
        .{ "MaxResults", try std.fmt.allocPrint(a, "{d}", .{options.max_results}) },
        .{ "NextToken", options.next_token },
    });
    const page = try parse(a, root);
    if (page.next_token) |next| if (std.mem.eql(u8, next, options.next_token orelse "")) return error.InvalidNextToken;
    return page;
}

pub const InstanceTarget = enum { running, stopped, terminated };
/// Waits until every instance reaches the state. `ids` holds 1 to 1000 instance IDs. Returns
/// `error.WaitFailed` if an instance moves to a state that AWS treats as a failure for the target,
/// such as `terminated` while waiting for `.running`.
pub fn waitForInstances(c: *Client, ids: []const S, target: InstanceTarget, options: wait.Options) !void {
    // Without IDs, AWS would describe every instance.
    if (ids.len == 0 or ids.len > 1000) return error.InvalidInstanceIds;
    const Poll = struct { ids: []const S, target: InstanceTarget };
    return wait.until(c, options, Poll{ .ids = ids, .target = target }, struct {
        fn check(poll: Poll, client: *Client, a: Allocator) !wait.Status {
            const fields = try a.alloc(q.Field, poll.ids.len);
            for (fields, poll.ids, 1..) |*field, id, n| field.* = .{ try std.fmt.allocPrint(a, "InstanceId.{d}", .{n}), id };
            const root = q.send(client, a, .DescribeInstances, fields) catch |err| {
                // A new instance can be unknown at first.
                const unknown = err == error.Aws and std.mem.eql(u8, client.last_aws_error.?.code, "InvalidInstanceID.NotFound");
                return if (unknown and poll.target == .running) .waiting else err;
            };
            return instancesStatus(poll.ids, poll.target, (try parse(a, root)).instances);
        }
    }.check);
}
fn instancesStatus(ids: []const S, target: InstanceTarget, instances: []const Instance) wait.Status {
    const failures: []const S = switch (target) {
        .running => &.{ "shutting-down", "terminated", "stopping" },
        .stopped => &.{ "pending", "shutting-down", "terminated" },
        .terminated => &.{ "pending", "stopping" },
    };
    var status: wait.Status = .ready;
    for (ids) |id| {
        const state = for (instances) |instance| {
            if (std.mem.eql(u8, instance.id, id)) break instance.state;
        } else "";
        for (failures) |failed| if (std.mem.eql(u8, state, failed)) return .failed;
        if (!std.mem.eql(u8, state, @tagName(target))) status = .waiting;
    }
    return status;
}

pub const Region = struct { name: S, endpoint: S, opt_in_status: ?S };
pub const Zone = struct { name: S, id: S, region: S, state: S };
pub fn describeRegions(c: *Client, a: Allocator) ![]const Region {
    return parseRegions(a, try q.send(c, a, .DescribeRegions, &.{}));
}
fn parseRegions(a: Allocator, root: *const q.Element) ![]const Region {
    const set = try q.child(root, "regionInfo");
    var rows: std.ArrayList(Region) = .empty;
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "item")) continue;
        const item = entry.element;
        try rows.append(a, .{ .name = try q.required(a, item, "regionName"), .endpoint = try q.required(a, item, "regionEndpoint"), .opt_in_status = try q.text(a, item, "optInStatus") });
    }
    return rows.items;
}
pub fn describeAvailabilityZones(c: *Client, a: Allocator) ![]const Zone {
    return parseZones(a, try q.send(c, a, .DescribeAvailabilityZones, &.{}));
}
fn parseZones(a: Allocator, root: *const q.Element) ![]const Zone {
    const set = try q.child(root, "availabilityZoneInfo");
    var rows: std.ArrayList(Zone) = .empty;
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "item")) continue;
        const item = entry.element;
        try rows.append(a, .{ .name = try q.required(a, item, "zoneName"), .id = try q.required(a, item, "zoneId"), .region = try q.required(a, item, "regionName"), .state = try q.required(a, item, "zoneState") });
    }
    return rows.items;
}
pub const Route = struct { ipv4: ?S, ipv6: ?S, gateway_id: ?S, state: S };
pub const RouteTable = struct { id: S, vpc_id: S, routes: []const Route };
pub const Attachment = struct { vpc_id: S, state: S };
pub const Gateway = struct { id: S, attachments: []const Attachment };
pub const RouteTables = struct { tables: []const RouteTable, next_token: ?S };
pub const Gateways = struct { gateways: []const Gateway, next_token: ?S };
fn fetchNetwork(c: *Client, a: Allocator, comptime op: @import("../../core/client.zig").Operation, options: Options) !*const q.Element {
    if (options.max_results < 5 or options.max_results > 1000) return error.InvalidPageSize;
    return q.send(c, a, op, &.{ .{ "MaxResults", try std.fmt.allocPrint(a, "{d}", .{options.max_results}) }, .{ "NextToken", options.next_token } });
}
pub fn describeRouteTables(c: *Client, a: Allocator, options: Options) !RouteTables {
    const root = try fetchNetwork(c, a, .DescribeRouteTables, options);
    const set = try q.child(root, "routeTableSet");
    var tables: std.ArrayList(RouteTable) = .empty;
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "item")) continue;
        try tables.append(a, try parseTable(a, entry.element));
    }
    return .{ .tables = tables.items, .next_token = try cursor(a, root, options.next_token) };
}
fn parseTable(a: Allocator, item: *const q.Element) !RouteTable {
    const set = try q.child(item, "routeSet");
    var routes: std.ArrayList(Route) = .empty;
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "item")) continue;
        const r = entry.element;
        try routes.append(a, .{ .ipv4 = try q.text(a, r, "destinationCidrBlock"), .ipv6 = try q.text(a, r, "destinationIpv6CidrBlock"), .gateway_id = try q.text(a, r, "gatewayId"), .state = try q.required(a, r, "state") });
    }
    return .{ .id = try q.required(a, item, "routeTableId"), .vpc_id = try q.required(a, item, "vpcId"), .routes = routes.items };
}
pub fn describeInternetGateways(c: *Client, a: Allocator, options: Options) !Gateways {
    const root = try fetchNetwork(c, a, .DescribeInternetGateways, options);
    const set = try q.child(root, "internetGatewaySet");
    var gateways: std.ArrayList(Gateway) = .empty;
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "item")) continue;
        const item = entry.element;
        var attachments: std.ArrayList(Attachment) = .empty;
        if (try q.optional(item, "attachmentSet")) |members| {
            for (members.children) |member| {
                if (member != .element or !q.named(members, member.element, "item")) continue;
                try attachments.append(a, .{ .vpc_id = try q.required(a, member.element, "vpcId"), .state = try q.required(a, member.element, "state") });
            }
        }
        try gateways.append(a, .{ .id = try q.required(a, item, "internetGatewayId"), .attachments = attachments.items });
    }
    return .{ .gateways = gateways.items, .next_token = try cursor(a, root, options.next_token) };
}
pub const Vpc = struct { id: S, cidr: S };
pub const Subnet = struct { id: S, vpc_id: S, zone: S, available_ipv4: u32 };
pub const Vpcs = struct { vpcs: []const Vpc, next_token: ?S };
pub const Subnets = struct { subnets: []const Subnet, next_token: ?S };

pub fn describeVpcs(c: *Client, a: Allocator, options: Options) !Vpcs {
    if (options.max_results < 5 or options.max_results > 1000) return error.InvalidPageSize;
    const root = try q.send(c, a, .DescribeVpcs, &.{ .{ "MaxResults", try std.fmt.allocPrint(a, "{d}", .{options.max_results}) }, .{ "NextToken", options.next_token } });
    const set = try q.child(root, "vpcSet");
    var out: std.ArrayList(Vpc) = .empty;
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "item")) continue;
        try out.append(a, .{ .id = try q.required(a, entry.element, "vpcId"), .cidr = try q.required(a, entry.element, "cidrBlock") });
    }
    return .{ .vpcs = out.items, .next_token = try cursor(a, root, options.next_token) };
}
pub const SecurityGroup = struct { id: S, name: S, vpc_id: S };
pub const SecurityGroups = struct { groups: []const SecurityGroup, next_token: ?S };
pub fn describeSecurityGroups(c: *Client, a: Allocator, vpc_id: ?S, options: Options) !SecurityGroups {
    if (options.max_results < 5 or options.max_results > 1000) return error.InvalidPageSize;
    const root = try q.send(c, a, .DescribeSecurityGroups, &.{ .{ "MaxResults", try std.fmt.allocPrint(a, "{d}", .{options.max_results}) }, .{ "NextToken", options.next_token }, .{ "Filter.1.Name", if (vpc_id != null) "vpc-id" else null }, .{ "Filter.1.Value.1", vpc_id } });
    return parseSecurityGroups(a, root, options.next_token);
}
fn parseSecurityGroups(a: Allocator, root: *const q.Element, previous: ?S) !SecurityGroups {
    const set = try q.child(root, "securityGroupInfo");
    var out: std.ArrayList(SecurityGroup) = .empty;
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "item")) continue;
        const item = entry.element;
        try out.append(a, .{ .id = try q.required(a, item, "groupId"), .name = try q.required(a, item, "groupName"), .vpc_id = try q.required(a, item, "vpcId") });
    }
    return .{ .groups = out.items, .next_token = try cursor(a, root, previous) };
}

pub fn describeSubnets(c: *Client, a: Allocator, vpc_id: ?S, options: Options) !Subnets {
    if (options.max_results < 5 or options.max_results > 1000) return error.InvalidPageSize;
    const root = try q.send(c, a, .DescribeSubnets, &.{ .{ "MaxResults", try std.fmt.allocPrint(a, "{d}", .{options.max_results}) }, .{ "NextToken", options.next_token }, .{ "Filter.1.Name", if (vpc_id != null) "vpc-id" else null }, .{ "Filter.1.Value.1", vpc_id } });
    return parseSubnets(a, root, options.next_token);
}
fn parseSubnets(a: Allocator, root: *const q.Element, previous: ?S) !Subnets {
    const set = try q.child(root, "subnetSet");
    var out: std.ArrayList(Subnet) = .empty;
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "item")) continue;
        const item = entry.element;
        try out.append(a, .{ .id = try q.required(a, item, "subnetId"), .vpc_id = try q.required(a, item, "vpcId"), .zone = try q.required(a, item, "availabilityZone"), .available_ipv4 = try std.fmt.parseInt(u32, try q.required(a, item, "availableIpAddressCount"), 10) });
    }
    return .{ .subnets = out.items, .next_token = try cursor(a, root, previous) };
}

fn nameTag(a: Allocator, instance: *const q.Element) !?S {
    const tags = try q.optional(instance, "tagSet") orelse return null;
    for (tags.children) |tag| {
        if (tag != .element or !q.named(tags, tag.element, "item")) continue;
        if (std.mem.eql(u8, try q.required(a, tag.element, "key"), "Name")) return q.text(a, tag.element, "value");
    }
    return null;
}

fn parse(a: Allocator, root: *const q.Element) !Page {
    const reservations = try q.child(root, "reservationSet");
    var out: std.ArrayList(Instance) = .empty;
    for (reservations.children) |res| {
        if (res != .element or !q.named(reservations, res.element, "item")) continue;
        const owner = try q.text(a, res.element, "ownerId");
        const instances = try q.child(res.element, "instancesSet");
        for (instances.children) |entry| {
            if (entry != .element or !q.named(instances, entry.element, "item")) continue;
            const item = entry.element;
            try out.append(a, .{
                .id = try q.required(a, item, "instanceId"),
                .state = try q.required(a, try q.child(item, "instanceState"), "name"),
                .instance_type = try q.text(a, item, "instanceType"),
                .name = try nameTag(a, item),
                .owner = owner,
                .private_ip = try q.text(a, item, "privateIpAddress"),
                .public_ip = try q.text(a, item, "ipAddress"),
            });
        }
    }
    return .{ .instances = out.items, .next_token = try cursor(a, root, null) };
}
fn cursor(a: Allocator, root: *const q.Element, previous: ?S) !?S {
    const next = try q.text(a, root, "nextToken") orelse return null;
    if (next.len == 0) return null;
    if (std.mem.eql(u8, next, previous orelse "")) return error.InvalidNextToken;
    return next;
}

test "EC2 reads only complete reservations and direct instance fields" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const empty = try parse(a, try q.root(a, "<r><reservationSet/><nextToken>t&amp;+</nextToken></r>", "r"));
    try std.testing.expectEqualStrings("t&+", empty.next_token orelse return error.MissingNextToken);
    try std.testing.expectEqual(@as(usize, 0), empty.instances.len);
    const nested = try q.root(a, "<r><reservationSet><item><instancesSet><item><groupSet><instanceId>bad</instanceId></groupSet></item></instancesSet></item></reservationSet></r>", "r");
    try std.testing.expectError(error.MissingField, parse(a, nested));
}

test "EC2 waits need every instance" {
    var instances: [2]Instance = @splat(.{ .id = "i-1", .state = "running", .instance_type = null, .name = null, .owner = null, .private_ip = null, .public_ip = null });
    instances[1].id = "i-2";
    const ids = &[_]S{ "i-1", "i-2" };
    try std.testing.expectEqual(.ready, instancesStatus(ids, .running, &instances));
    try std.testing.expectEqual(.waiting, instancesStatus(ids, .running, instances[0..1]));
    try std.testing.expectEqual(.waiting, instancesStatus(ids, .stopped, &instances));
    instances[1].state = "pending";
    try std.testing.expectEqual(.waiting, instancesStatus(ids, .running, &instances));
    instances[1].state = "terminated";
    // A failure counts even when an earlier instance is still waiting.
    instances[0].state = "pending";
    try std.testing.expectEqual(.failed, instancesStatus(ids, .running, &instances));
    try std.testing.expectEqual(.ready, instancesStatus(ids[1..], .terminated, &instances));
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    try std.testing.expectError(error.InvalidInstanceIds, waitForInstances(&client, &.{}, .running, .{}));
}

test "EC2 subnet availability uses the available IP count" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try q.root(a, "<r><subnetSet><item><subnetId>s</subnetId><vpcId>v</vpcId><availabilityZone>az</availabilityZone><availableIpAddressCount>12</availableIpAddressCount></item></subnetSet><nextToken>x</nextToken></r>", "r");
    const page = try parseSubnets(a, root, null);
    try std.testing.expectEqual(@as(u32, 12), page.subnets[0].available_ipv4);
    try std.testing.expectError(error.InvalidNextToken, parseSubnets(a, root, "x"));
}

test "EC2 security groups preserve names and VPC IDs" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try q.root(a, "<DescribeSecurityGroupsResponse><securityGroupInfo><item><groupId>sg-1</groupId><groupName>web</groupName><vpcId>vpc-1</vpcId></item></securityGroupInfo></DescribeSecurityGroupsResponse>", "DescribeSecurityGroupsResponse");
    const page = try parseSecurityGroups(a, root, null);
    try std.testing.expectEqual(1, page.groups.len);
    try std.testing.expectEqualStrings("web", page.groups[0].name);
    try std.testing.expectEqualStrings("vpc-1", page.groups[0].vpc_id);
}

test "EC2 geography distinguishes endpoint and physical zone ID" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const regions = try parseRegions(a, try q.root(a, "<r><regionInfo><item><regionName>r1</regionName><regionEndpoint>ec2.r1</regionEndpoint></item></regionInfo></r>", "r"));
    try std.testing.expectEqualStrings("ec2.r1", regions[0].endpoint);
    const zones = try parseZones(a, try q.root(a, "<r><availabilityZoneInfo><item><regionName>r1</regionName><zoneId>r1-az2</zoneId><zoneName>r1a</zoneName><zoneState>available</zoneState></item></availabilityZoneInfo></r>", "r"));
    try std.testing.expectEqualStrings("r1-az2", zones[0].id);
    try std.testing.expectEqualStrings("available", zones[0].state);
}

test "EC2 route table keeps IPv6 and missing gateway distinct" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const table = try parseTable(a, try q.root(a, "<item><routeTableId>t</routeTableId><vpcId>v</vpcId><routeSet><item><destinationIpv6CidrBlock>::/0</destinationIpv6CidrBlock><state>blackhole</state></item></routeSet></item>", "item"));
    const route = table.routes[0];
    try std.testing.expectEqualStrings("::/0", route.ipv6 orelse return error.MissingIpv6);
    try std.testing.expect(route.ipv4 == null and route.gateway_id == null);
    try std.testing.expectEqualStrings("blackhole", route.state);
}
