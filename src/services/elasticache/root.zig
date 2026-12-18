//! ElastiCache inventory. Each operation returns one page in the caller's arena.
const std = @import("std");
const api = @import("../../core/client.zig");
const q = @import("../../protocol/query.zig");
const S = []const u8;
const A = std.mem.Allocator;

pub const ClusterOptions = struct { cluster_id: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub const ReplicationOptions = struct { group_id: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub const SubnetOptions = struct { name: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub const Cluster = struct { id: S, engine: S, status: S, node_type: S, replication_group_id: ?S };
pub const ReplicationGroup = struct { id: S, status: S, description: ?S };
pub const SubnetGroup = struct { name: S, vpc_id: ?S, description: ?S };
pub fn Page(comptime T: type) type {
    return struct { items: []const T, marker: ?S };
}

pub fn describeCacheClusters(c: *api.Client, a: A, options: ClusterOptions) !Page(Cluster) {
    return fetch(Cluster, c, a, .DescribeCacheClusters, "CacheCluster", .{ "CacheClusterId", options.cluster_id }, options.max_records, options.marker);
}
pub fn describeReplicationGroups(c: *api.Client, a: A, options: ReplicationOptions) !Page(ReplicationGroup) {
    return fetch(ReplicationGroup, c, a, .DescribeReplicationGroups, "ReplicationGroup", .{ "ReplicationGroupId", options.group_id }, options.max_records, options.marker);
}
pub fn describeCacheSubnetGroups(c: *api.Client, a: A, options: SubnetOptions) !Page(SubnetGroup) {
    return fetch(SubnetGroup, c, a, .DescribeCacheSubnetGroups, "CacheSubnetGroup", .{ "CacheSubnetGroupName", options.name }, options.max_records, options.marker);
}

pub const ParameterGroup = struct { name: S, family: S };
pub const Parameter = struct { name: S, value: ?S, source: ?S, modifiable: bool };
pub const GroupOptions = struct { name: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub const ParameterOptions = struct { group: S, marker: ?S = null, max_records: u16 = 100 };
pub fn describeCacheParameterGroups(c: *api.Client, a: A, options: GroupOptions) !Page(ParameterGroup) {
    return fetch(ParameterGroup, c, a, .DescribeCacheParameterGroups, "CacheParameterGroup", .{ "CacheParameterGroupName", options.name }, options.max_records, options.marker);
}
/// Returns the Parameters collection, excluding node-type-specific settings.
pub fn describeCacheParameters(c: *api.Client, a: A, options: ParameterOptions) !Page(Parameter) {
    if (options.group.len == 0) return error.EmptyParameterGroup;
    return fetch(Parameter, c, a, .DescribeCacheParameters, "Parameter", .{ "CacheParameterGroupName", options.group }, options.max_records, options.marker);
}
fn parseParameter(a: A, node: *const q.Element) !Parameter {
    return .{ .name = try q.required(a, node, "ParameterName"), .value = try q.text(a, node, "ParameterValue"), .source = try q.text(a, node, "Source"), .modifiable = std.mem.eql(u8, try q.text(a, node, "IsModifiable") orelse "false", "true") };
}
fn checkSize(n: u16) !void {
    if (n < 20 or n > 100) return error.InvalidPageSize;
}
fn fetch(comptime T: type, c: *api.Client, a: A, comptime op: api.Operation, comptime tag: S, filter: q.Field, size: u16, marker: ?S) !Page(T) {
    try checkSize(size);
    const root = try q.send(c, a, op, &.{ filter, .{ "MaxRecords", try std.fmt.allocPrint(a, "{d}", .{size}) }, .{ "Marker", marker } });
    const result = try q.child(root, @tagName(op) ++ "Result");
    const next = try q.text(a, result, "Marker");
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, marker orelse "")) return error.InvalidNextToken;
    const container = try q.child(result, tag ++ "s");
    var items: std.ArrayList(T) = .empty;
    for (container.children) |entry| {
        if (entry != .element or !q.named(container, entry.element, tag)) continue;
        const node = entry.element;
        if (T == ParameterGroup) {
            try items.append(a, .{ .name = try q.required(a, node, "CacheParameterGroupName"), .family = try q.required(a, node, "CacheParameterGroupFamily") });
        } else if (T == Parameter) {
            try items.append(a, try parseParameter(a, node));
        } else if (T == Cluster) {
            try items.append(a, try parseCluster(a, node));
        } else if (T == ReplicationGroup) {
            try items.append(a, .{ .id = try q.required(a, node, "ReplicationGroupId"), .status = try q.required(a, node, "Status"), .description = try q.text(a, node, "Description") });
        } else {
            try items.append(a, .{ .name = try q.required(a, node, "CacheSubnetGroupName"), .vpc_id = try q.text(a, node, "VpcId"), .description = try q.text(a, node, "CacheSubnetGroupDescription") });
        }
    }
    return .{ .items = items.items, .marker = next };
}
fn parseCluster(a: A, node: *const q.Element) !Cluster {
    return .{ .id = try q.required(a, node, "CacheClusterId"), .engine = try q.required(a, node, "Engine"), .status = try q.required(a, node, "CacheClusterStatus"), .node_type = try q.required(a, node, "CacheNodeType"), .replication_group_id = try q.text(a, node, "ReplicationGroupId") };
}

test "ElastiCache page size includes 20 and 100" {
    try checkSize(20);
    try checkSize(100);
    try std.testing.expectError(error.InvalidPageSize, checkSize(19));
    try std.testing.expectError(error.InvalidPageSize, checkSize(101));
}
test "ElastiCache standalone clusters have no replication group" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const node = try q.root(a, "<CacheCluster><CacheClusterId>demo</CacheClusterId><Engine>memcached</Engine><CacheNodeType>cache.t3.micro</CacheNodeType><CacheClusterStatus>available</CacheClusterStatus></CacheCluster>", "CacheCluster");
    const cluster = try parseCluster(a, node);
    try std.testing.expect(cluster.replication_group_id == null);
    try std.testing.expectEqualStrings("demo", cluster.id);
}

test "ElastiCache parameter metadata preserves modifiability" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const node = try q.root(a, "<Parameter><ParameterName>timeout</ParameterName><IsModifiable>true</IsModifiable></Parameter>", "Parameter");
    const item = try parseParameter(a, node);
    try std.testing.expect(item.modifiable);
    try std.testing.expect(item.value == null);
}
