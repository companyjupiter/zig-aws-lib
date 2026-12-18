const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Options = struct { maxResults: u8 = 50, nextToken: ?S = null };
pub const Page = struct { detectorIds: []const S, nextToken: ?S = null };
pub const Detector = struct { status: S, findingPublishingFrequency: ?S = null, updatedAt: ?S = null };
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
fn listQuery(a: A, options: Options) !S {
    if (options.maxResults == 0 or options.maxResults > 50) return error.InvalidPageSize;
    if (options.nextToken) |token| return std.fmt.allocPrint(a, "maxResults={d}&nextToken={s}", .{ options.maxResults, try sig.escape(a, token, false) });
    return std.fmt.allocPrint(a, "maxResults={d}", .{options.maxResults});
}
pub fn listDetectors(c: *api.Client, a: A, options: Options) !Page {
    const page = try read(c, a, .ListDetectors, Page, "/detector", try listQuery(a, options));
    if (page.nextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, options.nextToken orelse "")) return error.InvalidNextToken;
    return page;
}
fn detectorPath(a: A, id: S) !S {
    if (id.len == 0 or id.len > 300) return error.InvalidDetectorId;
    for (id) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidDetectorId;
    return std.mem.concat(a, u8, &.{ "/detector/", id });
}
pub fn getDetector(c: *api.Client, a: A, id: S) !Detector {
    return read(c, a, .GetDetector, Detector, try detectorPath(a, id), "");
}
test "GuardDuty caps page size and escapes tokens" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("maxResults=50&nextToken=a%2Fb", try listQuery(a, .{ .nextToken = "a/b" }));
    try std.testing.expectError(error.InvalidPageSize, listQuery(a, .{ .maxResults = 51 }));
}
test "GuardDuty detector IDs stay within one path segment" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/detector/abc123", try detectorPath(a, "abc123"));
    for ([_]S{ "", "..", "a/b", "id?x" }) |id| try std.testing.expectError(error.InvalidDetectorId, detectorPath(a, id));
}
