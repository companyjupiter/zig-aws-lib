//! Read-only inventory for general-purpose S3 buckets.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const xml = @import("../../protocol/query.zig");
const S = []const u8;
const A = std.mem.Allocator;
const eq = std.mem.eql;

pub const BucketInfo = struct { name: S, region: ?S, created_at: ?S, arn: ?S };
pub const BucketPage = struct { items: []const BucketInfo, next_token: ?S };
pub const ListOptions = struct { prefix: ?S = null, region: ?S = null, max_buckets: u16 = 100, continuation_token: ?S = null };
pub const Versioning = struct {
    status: enum { unversioned, enabled, suspended },
    mfa_delete: ?bool = null,
};

fn listQuery(a: A, region: S, options: ListOptions) !S {
    if (options.max_buckets == 0 or options.max_buckets > 10000) return error.InvalidPageSize;
    var query = std.Io.Writer.Allocating.init(a);
    const w = &query.writer;
    if (options.region) |filter| {
        if (!eq(u8, region, filter)) return error.RegionMismatch;
        try w.writeAll("bucket-region=");
        try sig.writeEncoded(w, filter, false);
        try w.writeByte('&');
    }
    if (options.continuation_token) |token| {
        try w.writeAll("continuation-token=");
        try sig.writeEncoded(w, token, false);
        try w.writeByte('&');
    }
    try w.print("max-buckets={d}", .{options.max_buckets});
    if (options.prefix) |prefix| {
        try w.writeAll("&prefix=");
        try sig.writeEncoded(w, prefix, false);
    }
    return query.written();
}
pub fn listBuckets(c: *api.Client, a: A, options: ListOptions) !BucketPage {
    const reply = try c.request(a, .ListBuckets, .{ .host = try api.Operation.ListBuckets.host(a, c.region), .query = try listQuery(a, c.region, options) });
    const root = try xml.root(a, reply.body, "ListAllMyBucketsResult");
    const buckets = try xml.child(root, "Buckets");
    var items: std.ArrayList(BucketInfo) = .empty;
    for (buckets.children) |entry| {
        if (entry != .element or !xml.named(buckets, entry.element, "Bucket")) continue;
        const node = entry.element;
        try items.append(a, .{ .name = try xml.required(a, node, "Name"), .created_at = try xml.text(a, node, "CreationDate"), .region = try xml.text(a, node, "BucketRegion"), .arn = try xml.text(a, node, "BucketArn") });
    }
    const next = try xml.text(a, root, "ContinuationToken");
    if (next) |token| if (token.len == 0 or eq(u8, token, options.continuation_token orelse "")) return error.InvalidNextToken;
    return .{ .items = items.items, .next_token = next };
}
pub const Tag = struct { key: S, value: S };
pub fn parseTags(a: A, body: S) ![]const Tag {
    const root = try xml.root(a, body, "Tagging");
    const set = try xml.child(root, "TagSet");
    var tags: std.ArrayList(Tag) = .empty;
    for (set.children) |entry| {
        if (entry != .element or !xml.named(set, entry.element, "Tag")) continue;
        try tags.append(a, .{ .key = try xml.required(a, entry.element, "Key"), .value = try xml.text(a, entry.element, "Value") orelse return error.MissingField });
    }
    return tags.items;
}
pub fn parseLocation(a: A, body: S) !S {
    const root = try xml.root(a, body, "LocationConstraint");
    const value = try root.text(a);
    if (value.len == 0) return "us-east-1";
    if (eq(u8, value, "EU")) return "eu-west-1";
    return value;
}
pub fn parseVersioning(a: A, body: S) !Versioning {
    const root = try xml.root(a, body, "VersioningConfiguration");
    var result = Versioning{ .status = .unversioned };
    if (try xml.text(a, root, "Status")) |status| {
        result.status = if (eq(u8, status, "Enabled")) .enabled else if (eq(u8, status, "Suspended")) .suspended else return error.InvalidResponse;
    }
    if (try xml.text(a, root, "MfaDelete")) |value| {
        result.mfa_delete = if (eq(u8, value, "Enabled")) true else if (eq(u8, value, "Disabled")) false else return error.InvalidResponse;
    }
    return result;
}
test "S3 inventory encodes sorted regional filters and tokens" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const query = try listQuery(a, "us-east-1", .{ .region = "us-east-1", .continuation_token = "a+/=", .prefix = "zig-", .max_buckets = 10000 });
    try std.testing.expectEqualStrings("bucket-region=us-east-1&continuation-token=a%2B%2F%3D&max-buckets=10000&prefix=zig-", query);
    try std.testing.expectError(error.InvalidPageSize, listQuery(a, "us-east-1", .{ .max_buckets = 10001 }));
    try std.testing.expectError(error.RegionMismatch, listQuery(a, "us-east-1", .{ .region = "us-west-2" }));
}
test "S3 bucket location normalizes empty and legacy EU responses" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("us-east-1", try parseLocation(a, "<LocationConstraint/>"));
    try std.testing.expectEqualStrings("eu-west-1", try parseLocation(a, "<LocationConstraint>EU</LocationConstraint>"));
    try std.testing.expectEqualStrings("ap-south-1", try parseLocation(a, "<LocationConstraint>ap-south-1</LocationConstraint>"));
}
test "S3 bucket versioning distinguishes absent and suspended states" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expect((try parseVersioning(a, "<VersioningConfiguration/>")).status == .unversioned);
    const result = try parseVersioning(a, "<VersioningConfiguration><Status>Suspended</Status><MfaDelete>Enabled</MfaDelete></VersioningConfiguration>");
    try std.testing.expect(result.status == .suspended and result.mfa_delete == true);
}

test "S3 tags preserve empty values and decode XML entities" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const tags = try parseTags(a, "<Tagging><TagSet><Tag><Key>a&amp;b</Key><Value/></Tag></TagSet></Tagging>");
    try std.testing.expectEqualStrings("a&b", tags[0].key);
    try std.testing.expectEqualStrings("", tags[0].value);
    try std.testing.expectError(error.MissingField, parseTags(a, "<Tagging><TagSet><Tag><Key>a</Key></Tag></TagSet></Tagging>"));
}
