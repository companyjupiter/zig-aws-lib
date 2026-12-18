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

pub const SubnetGroup = struct { name: S, vpc_id: S, status: S, subnet_ids: []const S };
pub fn describeDBSubnetGroups(c: *api.Client, a: A, options: GroupOptions) !Page(SubnetGroup) {
    return fetch(SubnetGroup, c, a, .DescribeDBSubnetGroups, "DBSubnetGroup", options.name, options.max_records, options.marker);
}
pub const EngineVersion = struct { engine: S, version: S, family: S, status: ?S };
pub const EngineOptions = struct { engine: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub fn describeDBEngineVersions(c: *api.Client, a: A, options: EngineOptions) !Page(EngineVersion) {
    return fetch(EngineVersion, c, a, .DescribeDBEngineVersions, "DBEngineVersion", options.engine, options.max_records, options.marker);
}
pub const ParameterGroup = struct { name: S, family: S };
pub const Parameter = struct { name: S, value: ?S, source: ?S, apply_type: ?S };
pub const GroupOptions = struct { name: ?S = null, marker: ?S = null, max_records: u16 = 100 };
pub const ParameterOptions = struct { group: S, source: ?enum { user, system, engine_default } = null, marker: ?S = null, max_records: u16 = 100 };

pub fn describeDBParameterGroups(c: *api.Client, a: A, options: GroupOptions) !Page(ParameterGroup) {
    return fetch(ParameterGroup, c, a, .DescribeDBParameterGroups, "DBParameterGroup", options.name, options.max_records, options.marker);
}
pub fn describeDBParameters(c: *api.Client, a: A, options: ParameterOptions) !Page(Parameter) {
    try checkSize(options.max_records);
    if (options.group.len == 0) return error.InvalidGroupName;
    const root = try q.send(c, a, .DescribeDBParameters, &.{
        .{ "DBParameterGroupName", options.group },
        .{ "Source", if (options.source) |source| if (source == .engine_default) "engine-default" else @tagName(source) else null },
        .{ "MaxRecords", try std.fmt.allocPrint(a, "{d}", .{options.max_records}) },
        .{ "Marker", options.marker },
    });
    return parse(Parameter, a, try q.child(root, "DescribeDBParametersResult"), "Parameter", options.marker);
}
fn checkSize(n: u16) !void {
    if (n < 20 or n > 100) return error.InvalidPageSize;
}
fn fetch(comptime T: type, c: *api.Client, a: A, comptime op: api.Operation, comptime tag: S, id: ?S, size: u16, marker: ?S) !Page(T) {
    try checkSize(size);
    const root = try q.send(c, a, op, &.{
        .{ if (T == EngineVersion) "Engine" else if (T == SubnetGroup) "DBSubnetGroupName" else if (T == ParameterGroup) "DBParameterGroupName" else if (T == Cluster) "DBClusterIdentifier" else "DBInstanceIdentifier", id },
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
        if (T == EngineVersion) {
            try items.append(a, .{ .engine = try q.required(a, node, "Engine"), .version = try q.required(a, node, "EngineVersion"), .family = try q.required(a, node, "DBParameterGroupFamily"), .status = try q.text(a, node, "Status") });
        } else if (T == SubnetGroup) {
            var ids: std.ArrayList(S) = .empty;
            if (try q.optional(node, "Subnets")) |members| {
                for (members.children) |member| {
                    if (member != .element or !q.named(members, member.element, "Subnet")) continue;
                    try ids.append(a, try q.required(a, member.element, "SubnetIdentifier"));
                }
            }
            try items.append(a, .{ .name = try q.required(a, node, "DBSubnetGroupName"), .vpc_id = try q.required(a, node, "VpcId"), .status = try q.required(a, node, "SubnetGroupStatus"), .subnet_ids = ids.items });
        } else if (T == ParameterGroup) {
            try items.append(a, .{ .name = try q.required(a, node, "DBParameterGroupName"), .family = try q.required(a, node, "DBParameterGroupFamily") });
        } else if (T == Parameter) {
            try items.append(a, .{ .name = try q.required(a, node, "ParameterName"), .value = try q.text(a, node, "ParameterValue"), .source = try q.text(a, node, "Source"), .apply_type = try q.text(a, node, "ApplyType") });
        } else {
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

test "RDS parameter metadata permits missing values" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try q.root(a, "<r><Parameters><Parameter><ParameterName>demo</ParameterName><ApplyType>dynamic</ApplyType></Parameter></Parameters></r>", "r");
    const page = try parse(Parameter, a, root, "Parameter", null);
    try std.testing.expectEqualStrings("dynamic", page.items[0].apply_type orelse return error.MissingApplyType);
    try std.testing.expect(page.items[0].value == null);
}

test "RDS subnet groups preserve member identifiers" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const result = try q.root(a, "<r><DBSubnetGroups><DBSubnetGroup><DBSubnetGroupName>demo</DBSubnetGroupName><VpcId>vpc-a</VpcId><SubnetGroupStatus>Complete</SubnetGroupStatus><Subnets><Subnet><SubnetIdentifier>subnet-a</SubnetIdentifier></Subnet></Subnets></DBSubnetGroup></DBSubnetGroups></r>", "r");
    const page = try parse(SubnetGroup, a, result, "DBSubnetGroup", null);
    try std.testing.expectEqualStrings("subnet-a", page.items[0].subnet_ids[0]);
    try std.testing.expectEqualStrings("vpc-a", page.items[0].vpc_id);
}

test "RDS engine versions distinguish minor releases from family" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const result = try q.root(a, "<r><DBEngineVersions><DBEngineVersion><Engine>postgres</Engine><EngineVersion>16.5</EngineVersion><DBParameterGroupFamily>postgres16</DBParameterGroupFamily></DBEngineVersion></DBEngineVersions></r>", "r");
    const page = try parse(EngineVersion, a, result, "DBEngineVersion", null);
    try std.testing.expectEqualStrings("16.5", page.items[0].version);
    try std.testing.expectEqualStrings("postgres16", page.items[0].family);
    try std.testing.expect(page.items[0].status == null);
}
