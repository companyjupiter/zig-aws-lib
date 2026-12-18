//! Provisioned Redshift inventory. Names and markers use the caller's arena.
const std = @import("std");
const api = @import("../../core/client.zig");
const q = @import("../../protocol/query.zig");
const A = std.mem.Allocator;
const S = []const u8;
pub const Options = struct { name: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub const Cluster = struct { id: S, status: S, node_type: S, subnet_group: ?S };
pub const ParameterGroup = struct { name: S, family: S };
pub const SubnetGroup = struct { name: S, vpc_id: ?S };
pub fn Page(comptime T: type) type {
    return struct { items: []const T, marker: ?S };
}
fn checkSize(n: u16) !void {
    if (n < 20 or n > 100) return error.InvalidPageSize;
}
fn checkMarker(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn describeClusters(c: *api.Client, a: A, options: Options) !Page(Cluster) {
    return fetch(Cluster, c, a, options, .RedshiftDescribeClusters, "ClusterIdentifier", "Clusters", "Cluster");
}
pub fn describeClusterParameterGroups(c: *api.Client, a: A, options: Options) !Page(ParameterGroup) {
    return fetch(ParameterGroup, c, a, options, .DescribeClusterParameterGroups, "ParameterGroupName", "ParameterGroups", "ClusterParameterGroup");
}
pub fn describeClusterSubnetGroups(c: *api.Client, a: A, options: Options) !Page(SubnetGroup) {
    return fetch(SubnetGroup, c, a, options, .DescribeClusterSubnetGroups, "ClusterSubnetGroupName", "ClusterSubnetGroups", "ClusterSubnetGroup");
}
fn fetch(comptime T: type, c: *api.Client, a: A, options: Options, comptime op: api.Operation, comptime field: S, comptime list: S, comptime tag: S) !Page(T) {
    try checkSize(options.max_records);
    const root = try q.send(c, a, op, &.{
        .{ field, options.name },
        .{ "Marker", options.marker },
        .{ "MaxRecords", try std.fmt.allocPrint(a, "{d}", .{options.max_records}) },
    });
    const action = comptime op.action();
    const result = try q.child(root, action ++ "Result");
    const next = try q.text(a, result, "Marker");
    try checkMarker(options.marker, next);
    const container = try q.child(result, list);
    var items: std.ArrayList(T) = .empty;
    for (container.children) |entry| {
        if (entry != .element or !q.named(container, entry.element, tag)) continue;
        const node = entry.element;
        const name = try q.required(a, node, field);
        if (T == Cluster) {
            try items.append(a, .{ .id = name, .status = try q.required(a, node, "ClusterStatus"), .node_type = try q.required(a, node, "NodeType"), .subnet_group = try q.text(a, node, "ClusterSubnetGroupName") });
        } else if (T == ParameterGroup) {
            try items.append(a, .{ .name = name, .family = try q.required(a, node, "ParameterGroupFamily") });
        } else {
            try items.append(a, .{ .name = name, .vpc_id = try q.text(a, node, "VpcId") });
        }
    }
    return .{ .items = items.items, .marker = next };
}
test "Redshift page sizes include both endpoints" {
    try checkSize(20);
    try checkSize(100);
    try std.testing.expectError(error.InvalidPageSize, checkSize(19));
    try std.testing.expectError(error.InvalidPageSize, checkSize(101));
}
test "Redshift markers must advance" {
    try checkMarker("one", "two");
    try checkMarker("one", null);
    try std.testing.expectError(error.InvalidNextToken, checkMarker("one", "one"));
    try std.testing.expectError(error.InvalidNextToken, checkMarker("one", ""));
}
