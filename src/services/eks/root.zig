//! Amazon EKS clusters and managed node groups.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Clusters = struct { clusters: []const S = &.{}, nextToken: ?S = null };
pub const Cluster = struct { name: S, arn: S, version: ?S = null, status: ?S = null };
pub const Nodegroups = struct { nodegroups: []const S = &.{}, nextToken: ?S = null };
fn clusterPath(a: A, name: S, suffix: S) !S {
    if (name.len == 0 or name.len > 100 or !std.ascii.isAlphanumeric(name[0])) return error.InvalidClusterName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidClusterName;
    return std.mem.concat(a, u8, &.{ "/clusters/", name, suffix });
}
fn pageQuery(a: A, token: ?S) !S {
    if (token) |next| return std.fmt.allocPrint(a, "nextToken={s}", .{try sig.escape(a, next, false)});
    return "";
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
fn list(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, token: ?S) !T {
    const page = try read(c, a, op, T, path, try pageQuery(a, token));
    if (page.nextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, token orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn listClusters(c: *api.Client, a: A, token: ?S) !Clusters {
    return list(c, a, .EksListClusters, Clusters, "/clusters", token);
}
pub fn describeCluster(c: *api.Client, a: A, name: S) !Cluster {
    return (try read(c, a, .DescribeCluster, struct { cluster: Cluster }, try clusterPath(a, name, ""), "")).cluster;
}
pub fn listNodegroups(c: *api.Client, a: A, name: S, token: ?S) !Nodegroups {
    return list(c, a, .ListNodegroups, Nodegroups, try clusterPath(a, name, "/node-groups"), token);
}
test "EKS cluster names reject leading punctuation and path separators" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/clusters/zig-a_1/node-groups", try clusterPath(a, "zig-a_1", "/node-groups"));
    for ([_]S{ "", "-demo", "a/b" }) |name| try std.testing.expectError(error.InvalidClusterName, clusterPath(a, name, ""));
}
test "EKS pagination escapes tokens" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings("nextToken=a%2Fb", try pageQuery(arena.allocator(), "a/b"));
}
