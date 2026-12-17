//! Amazon EFS inventory.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const FileSystems = struct { FileSystems: []const struct { FileSystemId: S, SizeInBytes: struct { Value: u64 }, LifeCycleState: S }, NextMarker: ?S = null };
pub const Targets = struct { MountTargets: []const struct { MountTargetId: S, IpAddress: ?S = null, LifeCycleState: S }, NextMarker: ?S = null };
pub const Points = struct { AccessPoints: []const struct { AccessPointId: S, LifeCycleState: S }, NextToken: ?S = null };
fn pageQuery(a: A, id: ?S, comptime key: S, cursor: ?S) !S {
    const prefix = if (id) |fs| try std.fmt.allocPrint(a, "FileSystemId={s}", .{try sig.escape(a, fs, false)}) else "";
    const next = cursor orelse return prefix;
    return std.fmt.allocPrint(a, "{s}{s}" ++ key ++ "={s}", .{ prefix, if (id != null) "&" else "", try sig.escape(a, next, false) });
}
fn check(previous: ?S, next: ?S) !void {
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, previous orelse "")) return error.InvalidNextToken;
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
pub fn describeFileSystems(c: *api.Client, a: A, marker: ?S) !FileSystems {
    const page = try read(c, a, .EfsDescribeFileSystems, FileSystems, "/2015-02-01/file-systems", try pageQuery(a, null, "Marker", marker));
    try check(marker, page.NextMarker);
    return page;
}
pub fn describeMountTargets(c: *api.Client, a: A, id: S, marker: ?S) !Targets {
    const page = try read(c, a, .DescribeMountTargets, Targets, "/2015-02-01/mount-targets", try pageQuery(a, id, "Marker", marker));
    try check(marker, page.NextMarker);
    return page;
}
pub fn describeAccessPoints(c: *api.Client, a: A, id: S, token: ?S) !Points {
    const page = try read(c, a, .DescribeAccessPoints, Points, "/2015-02-01/access-points", try pageQuery(a, id, "NextToken", token));
    try check(token, page.NextToken);
    return page;
}
test "EFS marker and token queries escape cursors" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("FileSystemId=fs-123&NextToken=a%2Fb", try pageQuery(a, "fs-123", "NextToken", "a/b"));
    try std.testing.expectEqualStrings("Marker=x", try pageQuery(a, null, "Marker", "x"));
}
test "EFS pagination stops repeated cursors" {
    try check("a", "b");
    try std.testing.expectError(error.InvalidNextToken, check("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, check("a", ""));
}
