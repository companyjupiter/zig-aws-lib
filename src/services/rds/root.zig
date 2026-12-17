//! RDS Query API. Returned fields and pagination markers belong to the caller's arena.
const std = @import("std");
const api = @import("../../core/client.zig");
const q = @import("../../protocol/query.zig");
const S = []const u8;
const A = std.mem.Allocator;

pub const InstanceOptions = struct { instance_id: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub const ClusterOptions = struct { cluster_id: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub const SnapshotOptions = struct { instance_id: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub const Instance = struct { id: S, engine: S, status: S, instance_class: S };
pub const Cluster = struct { id: S, engine: S, status: S, endpoint: ?S };
pub const Snapshot = struct { id: S, instance_id: S, status: S, engine: S };
pub fn Page(comptime T: type) type {
    return struct { items: []const T, marker: ?S };
}

pub fn describeDBInstances(c: *api.Client, a: A, options: InstanceOptions) !Page(Instance) {
    return fetch(Instance, c, a, .DescribeDBInstances, "DBInstance", options.instance_id, options.max_records, options.marker);
}
pub fn describeDBClusters(c: *api.Client, a: A, options: ClusterOptions) !Page(Cluster) {
    return fetch(Cluster, c, a, .DescribeDBClusters, "DBCluster", options.cluster_id, options.max_records, options.marker);
}
pub fn describeDBSnapshots(c: *api.Client, a: A, options: SnapshotOptions) !Page(Snapshot) {
    return fetch(Snapshot, c, a, .DescribeDBSnapshots, "DBSnapshot", options.instance_id, options.max_records, options.marker);
}

fn checkSize(n: u16) !void {
    if (n < 20 or n > 100) return error.InvalidPageSize;
}
fn fetch(comptime T: type, c: *api.Client, a: A, comptime op: api.Operation, comptime tag: S, id: ?S, size: u16, marker: ?S) !Page(T) {
    try checkSize(size);
    const root = try q.send(c, a, op, &.{
        .{ if (T == Cluster) "DBClusterIdentifier" else "DBInstanceIdentifier", id },
        .{ "MaxRecords", try std.fmt.allocPrint(a, "{d}", .{size}) },
        .{ "Marker", marker },
    });
    return parse(T, a, try q.child(root, @tagName(op) ++ "Result"), tag, marker);
}
fn parse(comptime T: type, a: A, result: *const q.Element, comptime tag: S, previous: ?S) !Page(T) {
    const next = try q.text(a, result, "Marker");
    if (next) |token| if (std.mem.eql(u8, token, previous orelse "") or token.len == 0) return error.InvalidNextToken;
    const container = try q.child(result, tag ++ "s");
    var items: std.ArrayList(T) = .empty;
    for (container.children) |entry| {
        if (entry != .element or !q.named(container, entry.element, tag)) continue;
        const node = entry.element;
        const id = try q.required(a, node, tag ++ "Identifier");
        const engine = try q.required(a, node, "Engine");
        const status = try q.required(a, node, if (T == Instance) "DBInstanceStatus" else "Status");
        if (T == Instance) {
            try items.append(a, .{ .id = id, .engine = engine, .status = status, .instance_class = try q.required(a, node, "DBInstanceClass") });
        } else if (T == Cluster) {
            try items.append(a, .{ .id = id, .engine = engine, .status = status, .endpoint = try q.text(a, node, "Endpoint") });
        } else {
            try items.append(a, .{ .id = id, .engine = engine, .status = status, .instance_id = try q.required(a, node, "DBInstanceIdentifier") });
        }
    }
    return .{ .items = items.items, .marker = next };
}

test "RDS page limits include 20 and 100" {
    try checkSize(20);
    try checkSize(100);
    try std.testing.expectError(error.InvalidPageSize, checkSize(19));
    try std.testing.expectError(error.InvalidPageSize, checkSize(101));
}
test "RDS pagination rejects repeated markers on empty pages" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const result = try q.root(a, "<r><DBSnapshots/><Marker>abc</Marker></r>", "r");
    const page = try parse(Snapshot, a, result, "DBSnapshot", null);
    try std.testing.expectEqual(@as(usize, 0), page.items.len);
    try std.testing.expectEqualStrings("abc", page.marker.?);
    try std.testing.expectError(error.InvalidNextToken, parse(Snapshot, a, result, "DBSnapshot", page.marker));
}
