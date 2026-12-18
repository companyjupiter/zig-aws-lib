//! CodeArtifact metadata, with no package downloads or authorization tokens.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Domain = struct { name: S, owner: S, arn: S, status: S };
pub const Repository = struct { name: S, domainName: S, domainOwner: S, arn: S, description: ?S = null, administratorAccount: ?S = null, upstreams: []const struct { repositoryName: S } = &.{} };
pub const Options = struct { maxResults: u16 = 100, nextToken: ?S = null };
pub const Domains = struct { domains: []const Domain = &.{}, nextToken: ?S = null };
pub const Repositories = struct { repositories: []const Repository = &.{}, nextToken: ?S = null };
fn checkSize(n: u16) !void {
    if (n == 0 or n > 1000) return error.InvalidPageSize;
}
fn advance(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
fn scope(a: A, domain: S, owner: ?S) !S {
    const name = try sig.escape(a, domain, false);
    if (owner) |id| return std.fmt.allocPrint(a, "domain={s}&domain-owner={s}", .{ name, try sig.escape(a, id, false) });
    return std.fmt.allocPrint(a, "domain={s}", .{name});
}
pub fn listDomains(c: *api.Client, a: A, options: Options) !Domains {
    try checkSize(options.maxResults);
    const op = api.Operation.ListDomains;
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = "/v1/domains", .body = try json.encode(a, options) });
    const page = try json.decode(Domains, a, reply.body);
    try advance(options.nextToken, page.nextToken);
    return page;
}
pub fn listRepositoriesInDomain(c: *api.Client, a: A, domain: S, owner: ?S, options: Options) !Repositories {
    try checkSize(options.maxResults);
    const op = api.Operation.ListRepositoriesInDomain;
    const suffix = if (options.nextToken) |token| try std.fmt.allocPrint(a, "&next-token={s}", .{try sig.escape(a, token, false)}) else "";
    const query = try std.fmt.allocPrint(a, "{s}&max-results={d}{s}", .{ try scope(a, domain, owner), options.maxResults, suffix });
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = "/v1/domain/repositories", .query = query });
    const page = try json.decode(Repositories, a, reply.body);
    try advance(options.nextToken, page.nextToken);
    return page;
}
pub fn describeRepository(c: *api.Client, a: A, domain: S, owner: ?S, name: S) !Repository {
    const op = api.Operation.DescribeRepository;
    const query = try std.fmt.allocPrint(a, "{s}&repository={s}", .{ try scope(a, domain, owner), try sig.escape(a, name, false) });
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = "/v1/repository", .query = query });
    return (try json.decode(struct { repository: Repository }, a, reply.body)).repository;
}
test "CodeArtifact page limits accept 1000" {
    try checkSize(1000);
    try std.testing.expectError(error.InvalidPageSize, checkSize(1001));
    try std.testing.expectError(error.InvalidPageSize, checkSize(0));
}
test "CodeArtifact domain owner query is encoded" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("domain=a%26b&domain-owner=123456789012", try scope(a, "a&b", "123456789012"));
    try std.testing.expectEqualStrings("domain=demo", try scope(a, "demo", null));
}
