//! CloudFront distribution and cache policy metadata. Slices live in the caller's arena.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const xml = @import("../../protocol/query.zig");
const S = []const u8;
const A = std.mem.Allocator;
const eq = std.mem.eql;
const base = "/2020-05-31/";
pub const InvalidationSummary = struct { id: S, status: S, created_at: S };
pub const Invalidation = struct { summary: InvalidationSummary, caller_reference: S, paths: []const S };
fn summary(a: A, node: *const xml.Element) !InvalidationSummary {
    return .{ .id = try xml.required(a, node, "Id"), .status = try xml.required(a, node, "Status"), .created_at = try xml.required(a, node, "CreateTime") };
}
pub fn listInvalidations(c: *api.Client, a: A, distribution_id: S, options: Options) !Page(InvalidationSummary) {
    const path = try std.mem.concat(a, u8, &.{ try itemPath(a, "distribution", distribution_id), "/invalidation" });
    const root = try read(c, a, .ListInvalidations, path, try pageQuery(a, options, null), "InvalidationList");
    return parsePage(InvalidationSummary, a, root, options.marker);
}
fn parseInvalidation(a: A, node: *const xml.Element) !Invalidation {
    const batch = try xml.child(node, "InvalidationBatch");
    const paths = try xml.child(batch, "Paths");
    var items: std.ArrayList(S) = .empty;
    if (try xml.optional(paths, "Items")) |list| {
        for (list.children) |entry| {
            if (entry == .element and xml.named(list, entry.element, "Path")) try items.append(a, try entry.element.text(a));
        }
    }
    const count = try std.fmt.parseInt(usize, try xml.required(a, paths, "Quantity"), 10);
    if (count != items.items.len) return error.InvalidPathCount;
    return .{ .summary = try summary(a, node), .caller_reference = try xml.required(a, batch, "CallerReference"), .paths = items.items };
}
pub fn getInvalidation(c: *api.Client, a: A, distribution_id: S, id: S) !Invalidation {
    const path = try std.mem.concat(a, u8, &.{ try itemPath(a, "distribution", distribution_id), "/invalidation/", try checkedId(id) });
    return parseInvalidation(a, try read(c, a, .GetInvalidation, path, "", "Invalidation"));
}
pub const Distribution = struct { id: S, domain: S, status: S, default_cache_policy_id: ?S };
pub const Policy = struct { id: S, name: S, min_ttl: u64, default_ttl: ?u64, max_ttl: ?u64 };
pub const PolicyType = enum { managed, custom };
pub const Options = struct { marker: ?S = null, max_items: u32 = 100 };
pub const PolicyOptions = struct { marker: ?S = null, max_items: u32 = 100, kind: ?PolicyType = null };
pub fn Page(comptime T: type) type {
    return struct { items: []const T, next_marker: ?S };
}

fn checkedId(id: S) !S {
    if (id.len == 0) return error.InvalidResourceId;
    for (id) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-') return error.InvalidResourceId;
    return id;
}
fn itemPath(a: A, comptime collection: S, id: S) !S {
    return std.mem.concat(a, u8, &.{ base ++ collection ++ "/", try checkedId(id) });
}
fn pageQuery(a: A, options: Options, kind: ?PolicyType) !S {
    if (options.max_items == 0) return error.InvalidPageSize;
    var query = std.Io.Writer.Allocating.init(a);
    const w = &query.writer;
    if (options.marker) |marker| {
        try w.writeAll("Marker=");
        try sig.writeEncoded(w, marker, false);
        try w.writeByte('&');
    }
    try w.print("MaxItems={d}", .{options.max_items});
    if (kind) |value| try w.print("&Type={s}", .{@tagName(value)});
    return query.written();
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, path: S, query: S, root: S) !*const xml.Element {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return xml.root(a, reply.body, root);
}
fn distribution(a: A, node: *const xml.Element) !Distribution {
    const config = try xml.optional(node, "DistributionConfig") orelse node;
    const behavior = try xml.child(config, "DefaultCacheBehavior");
    return .{ .id = try xml.required(a, node, "Id"), .domain = try xml.required(a, node, "DomainName"), .status = try xml.required(a, node, "Status"), .default_cache_policy_id = try xml.text(a, behavior, "CachePolicyId") };
}
fn policy(a: A, node: *const xml.Element) !Policy {
    const config = try xml.child(node, "CachePolicyConfig");
    return .{ .id = try xml.required(a, node, "Id"), .name = try xml.required(a, config, "Name"), .min_ttl = try std.fmt.parseInt(u64, try xml.required(a, config, "MinTTL"), 10), .default_ttl = if (try xml.text(a, config, "DefaultTTL")) |value| try std.fmt.parseInt(u64, value, 10) else null, .max_ttl = if (try xml.text(a, config, "MaxTTL")) |value| try std.fmt.parseInt(u64, value, 10) else null };
}
fn parsePage(comptime T: type, a: A, node: *const xml.Element, marker: ?S) !Page(T) {
    const next = try xml.text(a, node, "NextMarker");
    if (next) |token| if (token.len == 0 or eq(u8, token, marker orelse "")) return error.InvalidNextToken;
    if (T != Policy and next == null and eq(u8, try xml.required(a, node, "IsTruncated"), "true")) return error.InvalidNextToken;
    var items: std.ArrayList(T) = .empty;
    if (try xml.optional(node, "Items")) |list| {
        for (list.children) |item| {
            if (item != .element or !xml.named(list, item.element, if (T == Distribution) "DistributionSummary" else if (T == InvalidationSummary) "InvalidationSummary" else "CachePolicySummary")) continue;
            try items.append(a, if (T == Distribution) try distribution(a, item.element) else if (T == InvalidationSummary) try summary(a, item.element) else try policy(a, try xml.child(item.element, "CachePolicy")));
        }
    }
    return .{ .items = items.items, .next_marker = next };
}
pub fn listDistributions(c: *api.Client, a: A, options: Options) !Page(Distribution) {
    const root = try read(c, a, .ListDistributions, base ++ "distribution", try pageQuery(a, options, null), "DistributionList");
    return parsePage(Distribution, a, root, options.marker);
}
pub fn getDistribution(c: *api.Client, a: A, id: S) !Distribution {
    return distribution(a, try read(c, a, .GetDistribution, try itemPath(a, "distribution", id), "", "Distribution"));
}
pub fn listCachePolicies(c: *api.Client, a: A, options: PolicyOptions) !Page(Policy) {
    const query = try pageQuery(a, .{ .marker = options.marker, .max_items = options.max_items }, options.kind);
    return parsePage(Policy, a, try read(c, a, .ListCachePolicies, base ++ "cache-policy", query, "CachePolicyList"), options.marker);
}
pub fn getCachePolicy(c: *api.Client, a: A, id: S) !Policy {
    return policy(a, try read(c, a, .GetCachePolicy, try itemPath(a, "cache-policy", id), "", "CachePolicy"));
}

test "CloudFront pagination preserves filters and encodes markers" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("Marker=a%2B%2F&MaxItems=5&Type=managed", try pageQuery(a, .{ .marker = "a+/", .max_items = 5 }, .managed));
    try std.testing.expectError(error.InvalidPageSize, pageQuery(a, .{ .max_items = 0 }, null));
    try std.testing.expectError(error.InvalidResourceId, itemPath(a, "distribution", "../test"));
}
test "CloudFront legacy behaviors may lack a cache policy" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const node = try xml.root(a, "<Distribution><Id>E123</Id><DomainName>demo.example</DomainName><Status>Deployed</Status><DistributionConfig><DefaultCacheBehavior><TargetOriginId>demo</TargetOriginId></DefaultCacheBehavior></DistributionConfig></Distribution>", "Distribution");
    const item = try distribution(a, node);
    try std.testing.expect(item.default_cache_policy_id == null);
    try std.testing.expectEqualStrings("demo.example", item.domain);
}

test "CloudFront invalidation rejects missing paths" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try xml.root(a, "<Invalidation><InvalidationBatch><Paths><Quantity>2</Quantity><Items><Path>/a</Path></Items></Paths></InvalidationBatch></Invalidation>", "Invalidation");
    try std.testing.expectError(error.InvalidPathCount, parseInvalidation(a, root));
}
