//! OpenSearch Service domain inventory.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
const base = "/2021-01-01/opensearch";
pub const Domain = struct { DomainName: S, EngineType: ?S = null };
pub const Status = struct { DomainName: S, DomainId: S, ARN: S, EngineVersion: ?S = null, Processing: ?bool = null, ClusterConfig: struct { InstanceType: ?S = null, InstanceCount: ?u32 = null } };
pub const Options = struct { maxResults: u32 = 25, nextToken: ?S = null };
pub const Versions = struct { Versions: []const S, NextToken: ?S = null };
fn domainPath(a: A, name: S) !S {
    if (name.len < 3 or name.len > 28 or !std.ascii.isLower(name[0])) return error.InvalidDomainName;
    for (name) |ch| if (!std.ascii.isLower(ch) and !std.ascii.isDigit(ch) and ch != '-') return error.InvalidDomainName;
    return std.mem.concat(a, u8, &.{ base ++ "/domain/", name });
}
fn pageQuery(a: A, options: Options) !S {
    if (options.maxResults == 0 or options.maxResults > 100) return error.InvalidPageSize;
    if (options.nextToken) |next| return std.fmt.allocPrint(a, "maxResults={d}&nextToken={s}", .{ options.maxResults, try sig.escape(a, next, false) });
    return std.fmt.allocPrint(a, "maxResults={d}", .{options.maxResults});
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
pub fn listDomainNames(c: *api.Client, a: A) ![]const Domain {
    return (try read(c, a, .ListDomainNames, struct { DomainNames: []const Domain }, "/2021-01-01/domain", "")).DomainNames;
}
pub fn describeDomain(c: *api.Client, a: A, name: S) !Status {
    return (try read(c, a, .DescribeDomain, struct { DomainStatus: Status }, try domainPath(a, name), "")).DomainStatus;
}
pub fn listVersions(c: *api.Client, a: A, options: Options) !Versions {
    const page = try read(c, a, .ListVersions, Versions, base ++ "/versions", try pageQuery(a, options));
    if (page.NextToken) |token| if (token.len == 0 or std.mem.eql(u8, token, options.nextToken orelse "")) return error.InvalidNextToken;
    return page;
}
test "OpenSearch domain paths require lowercase domain names" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_]S{ "ab", "1abc", "Abe", "a/b", "abcdefghijklmnopqrstuvwxyzabc" }) |name| try std.testing.expectError(error.InvalidDomainName, domainPath(a, name));
    try std.testing.expectEqualStrings("/2021-01-01/opensearch/domain/a-1", try domainPath(a, "a-1"));
}
test "OpenSearch version queries encode tokens and cap pages at 100" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectError(error.InvalidPageSize, pageQuery(a, .{ .maxResults = 101 }));
    try std.testing.expectEqualStrings("maxResults=100&nextToken=a%2B%2F%3D", try pageQuery(a, .{ .maxResults = 100, .nextToken = "a+/=" }));
}
