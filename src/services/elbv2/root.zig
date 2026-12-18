const std = @import("std");
const api = @import("../../core/client.zig");
const q = @import("../../protocol/query.zig");
const A = std.mem.Allocator;
const S = []const u8;
pub fn Page(comptime T: type) type {
    return struct { items: []const T, next_token: ?S };
}

pub const TargetHealth = struct { id: S, port: ?u16, state: S, reason: ?S, description: ?S };
pub fn describeTargetHealth(c: *api.Client, a: A, arn: S) ![]const TargetHealth {
    const doc = try q.send(c, a, .DescribeTargetHealth, &.{.{ "TargetGroupArn", arn }});
    return (try parse(TargetHealth, a, try q.child(doc, "DescribeTargetHealthResult"), "TargetHealthDescriptions", null)).items;
}
pub const Balancer = struct { name: S, arn: S, kind: S };
pub const Listener = struct { arn: S, protocol: ?S, port: ?u16 };
pub const TargetGroup = struct { name: S, arn: S, target_type: ?S };
pub fn describeLoadBalancers(c: *api.Client, a: A, marker: ?S) !Page(Balancer) {
    return fetch(Balancer, c, a, .DescribeLoadBalancers, "LoadBalancers", null, marker);
}
pub fn describeListeners(c: *api.Client, a: A, arn: S, marker: ?S) !Page(Listener) {
    return fetch(Listener, c, a, .DescribeListeners, "Listeners", arn, marker);
}
pub fn describeTargetGroups(c: *api.Client, a: A, arn: ?S, marker: ?S) !Page(TargetGroup) {
    return fetch(TargetGroup, c, a, .DescribeTargetGroups, "TargetGroups", arn, marker);
}
fn fetch(comptime T: type, c: *api.Client, a: A, comptime op: api.Operation, comptime container: S, arn: ?S, marker: ?S) !Page(T) {
    const doc = try q.send(c, a, op, &.{ .{ "LoadBalancerArn", arn }, .{ "Marker", marker } });
    return parse(T, a, try q.child(doc, @tagName(op) ++ "Result"), container, marker);
}
fn parse(comptime T: type, a: A, result: *const q.Element, comptime container: S, marker: ?S) !Page(T) {
    const next = try q.text(a, result, "NextMarker");
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, marker orelse "")) return error.InvalidNextToken;
    var out: std.ArrayList(T) = .empty;
    const set = try q.child(result, container);
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "member")) continue;
        const item = entry.element;
        if (T == TargetHealth) {
            const target = try q.child(item, "Target");
            const health = try q.child(item, "TargetHealth");
            const port = try q.text(a, target, "Port");
            try out.append(a, .{ .id = try q.required(a, target, "Id"), .port = if (port) |p| try std.fmt.parseInt(u16, p, 10) else null, .state = try q.required(a, health, "State"), .reason = try q.text(a, health, "Reason"), .description = try q.text(a, health, "Description") });
        } else if (T == Balancer) {
            try out.append(a, .{ .name = try q.required(a, item, "LoadBalancerName"), .arn = try q.required(a, item, "LoadBalancerArn"), .kind = try q.required(a, item, "Type") });
        } else if (T == Listener) {
            const port = try q.text(a, item, "Port");
            try out.append(a, .{ .arn = try q.required(a, item, "ListenerArn"), .protocol = try q.text(a, item, "Protocol"), .port = if (port) |p| try std.fmt.parseInt(u16, p, 10) else null });
        } else {
            try out.append(a, .{ .name = try q.required(a, item, "TargetGroupName"), .arn = try q.required(a, item, "TargetGroupArn"), .target_type = try q.text(a, item, "TargetType") });
        }
    }
    return .{ .items = out.items, .next_token = next };
}
test "ELB listeners preserve port numbers and reject repeated markers" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try q.root(a, "<r><Listeners><member><ListenerArn>abc</ListenerArn><Port>443</Port></member></Listeners><NextMarker>x</NextMarker></r>", "r");
    const page = try parse(Listener, a, root, "Listeners", null);
    try std.testing.expect(page.items[0].port == 443);
    try std.testing.expectError(error.InvalidNextToken, parse(Listener, a, root, "Listeners", "x"));
}

test "ELB target health preserves failure reason without port" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try q.root(a, "<r><TargetHealthDescriptions><member><Target><Id>demo</Id></Target><TargetHealth><State>unhealthy</State><Reason>Target.Timeout</Reason></TargetHealth></member></TargetHealthDescriptions></r>", "r");
    const page = try parse(TargetHealth, a, root, "TargetHealthDescriptions", null);
    try std.testing.expectEqual(1, page.items.len);
    try std.testing.expect(page.items[0].port == null);
    try std.testing.expectEqualStrings("Target.Timeout", page.items[0].reason.?);
}
