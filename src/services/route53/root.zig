//! Route 53 hosted zones and resource record sets. All slices use the caller's arena.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const xml = @import("../../protocol/query.zig");
const S = []const u8;
const A = std.mem.Allocator;
const eq = std.mem.eql;
const fmt = std.fmt.allocPrint;
const base = "/2013-04-01/hostedzone";

pub const Tag = struct { key: S, value: ?S };
pub const TaggedResource = union(enum) { hostedzone: S, healthcheck: S };
fn tagPath(a: A, resource: TaggedResource) !S {
    const id = switch (resource) {
        .hostedzone => |zone| try zoneId(zone),
        .healthcheck => |check| blk: {
            if (check.len == 0 or check.len > 64) return error.InvalidHealthCheckId;
            for (check) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-') return error.InvalidHealthCheckId;
            break :blk check;
        },
    };
    return fmt(a, "/2013-04-01/tags/{s}/{s}", .{ @tagName(resource), id });
}
pub fn listTagsForResource(c: *api.Client, a: A, resource: TaggedResource) ![]const Tag {
    const root = try read(c, a, .ListTagsForResource, try tagPath(a, resource), "");
    const set = try xml.child(root, "ResourceTagSet");
    const list = try xml.optional(set, "Tags") orelse return &.{};
    var tags: std.ArrayList(Tag) = .empty;
    for (list.children) |entry| {
        if (entry != .element or !xml.named(list, entry.element, "Tag")) continue;
        try tags.append(a, .{ .key = try xml.required(a, entry.element, "Key"), .value = try xml.text(a, entry.element, "Value") });
    }
    return tags.items;
}

pub const Zone = struct { id: S, name: S, private: ?bool, count: ?u64 };
pub const Zones = struct { items: []const Zone, next_marker: ?S };
pub const ZoneOptions = struct { marker: ?S = null, max_items: u16 = 100 };
pub const Cursor = struct { name: S, record_type: S, identifier: ?S = null };
pub const RecordOptions = struct { cursor: ?Cursor = null, max_items: u16 = 100 };
pub const Record = struct { name: S, record_type: S, identifier: ?S, ttl: ?u64, values: []const S, alias_dns_name: ?S };
pub const Records = struct { items: []const Record, next: ?Cursor };

fn zoneId(input: S) !S {
    const prefix = "/hostedzone/";
    const id = if (std.mem.startsWith(u8, input, prefix)) input[prefix.len..] else input;
    if (id.len == 0 or id.len > 32) return error.InvalidZoneId;
    for (id) |ch| if (!std.ascii.isAlphanumeric(ch)) return error.InvalidZoneId;
    return id;
}
fn boolean(value: S) !bool {
    if (eq(u8, value, "true")) return true;
    if (eq(u8, value, "false")) return false;
    return error.InvalidResponse;
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, path: S, query: S) !*const xml.Element {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return xml.root(a, reply.body, @tagName(op) ++ "Response");
}
fn parseZone(a: A, node: *const xml.Element) !Zone {
    const private = if (try xml.optional(node, "Config")) |config| try xml.text(a, config, "PrivateZone") else null;
    return .{ .id = try zoneId(try xml.required(a, node, "Id")), .name = try xml.required(a, node, "Name"), .private = if (private) |v| try boolean(v) else null, .count = if (try xml.text(a, node, "ResourceRecordSetCount")) |v| try std.fmt.parseInt(u64, v, 10) else null };
}
pub fn listHostedZones(c: *api.Client, a: A, options: ZoneOptions) !Zones {
    if (options.max_items == 0) return error.InvalidPageSize;
    const query = if (options.marker) |marker| try fmt(a, "marker={s}&maxitems={d}", .{ try sig.escape(a, marker, false), options.max_items }) else try fmt(a, "maxitems={d}", .{options.max_items});
    const root = try read(c, a, .ListHostedZones, base, query);
    const list = try xml.child(root, "HostedZones");
    var zones: std.ArrayList(Zone) = .empty;
    for (list.children) |entry| {
        if (entry == .element and xml.named(list, entry.element, "HostedZone")) try zones.append(a, try parseZone(a, entry.element));
    }
    const next = if (try boolean(try xml.required(a, root, "IsTruncated"))) try xml.required(a, root, "NextMarker") else null;
    if (next) |marker| if (eq(u8, marker, options.marker orelse "")) return error.InvalidNextToken;
    return .{ .items = zones.items, .next_marker = next };
}
pub fn getHostedZone(c: *api.Client, a: A, id: S) !Zone {
    const root = try read(c, a, .GetHostedZone, try fmt(a, base ++ "/{s}", .{try zoneId(id)}), "");
    return parseZone(a, try xml.child(root, "HostedZone"));
}

fn recordQuery(a: A, options: RecordOptions) !S {
    if (options.max_items == 0) return error.InvalidPageSize;
    const cursor = options.cursor orelse return fmt(a, "maxitems={d}", .{options.max_items});
    const prefix = if (cursor.identifier) |id| try fmt(a, "identifier={s}&", .{try sig.escape(a, id, false)}) else "";
    return fmt(a, "{s}maxitems={d}&name={s}&type={s}", .{ prefix, options.max_items, try sig.escape(a, cursor.name, false), try sig.escape(a, cursor.record_type, false) });
}
fn parseRecord(a: A, node: *const xml.Element) !Record {
    var values: std.ArrayList(S) = .empty;
    if (try xml.optional(node, "ResourceRecords")) |list| {
        for (list.children) |item| {
            if (item == .element and xml.named(list, item.element, "ResourceRecord")) try values.append(a, try xml.required(a, item.element, "Value"));
        }
    }
    return .{ .name = try xml.required(a, node, "Name"), .record_type = try xml.required(a, node, "Type"), .identifier = try xml.text(a, node, "SetIdentifier"), .ttl = if (try xml.text(a, node, "TTL")) |v| try std.fmt.parseInt(u64, v, 10) else null, .values = values.items, .alias_dns_name = if (try xml.optional(node, "AliasTarget")) |target| try xml.required(a, target, "DNSName") else null };
}
pub fn listResourceRecordSets(c: *api.Client, a: A, id: S, options: RecordOptions) !Records {
    const root = try read(c, a, .ListResourceRecordSets, try fmt(a, base ++ "/{s}/rrset", .{try zoneId(id)}), try recordQuery(a, options));
    const list = try xml.child(root, "ResourceRecordSets");
    var items: std.ArrayList(Record) = .empty;
    for (list.children) |entry| {
        if (entry == .element and xml.named(list, entry.element, "ResourceRecordSet")) try items.append(a, try parseRecord(a, entry.element));
    }
    var next: ?Cursor = null;
    if (try boolean(try xml.required(a, root, "IsTruncated"))) {
        const cursor = Cursor{ .name = try xml.required(a, root, "NextRecordName"), .record_type = try xml.required(a, root, "NextRecordType"), .identifier = try xml.text(a, root, "NextRecordIdentifier") };
        if (options.cursor) |prev| if (eq(u8, prev.name, cursor.name) and eq(u8, prev.record_type, cursor.record_type) and eq(u8, prev.identifier orelse "", cursor.identifier orelse "")) return error.InvalidNextToken;
        next = cursor;
    }
    return .{ .items = items.items, .next = next };
}

test "Route 53 zone paths normalize only the hosted zone prefix" {
    try std.testing.expectEqualStrings("ZDEMO", try zoneId("/hostedzone/ZDEMO"));
    try std.testing.expectEqualStrings("ZDEMO", try zoneId("ZDEMO"));
    for ([_]S{ "", "/hostedzone/", "../demo", "Z/demo" }) |bad| try std.testing.expectError(error.InvalidZoneId, zoneId(bad));
}
test "Route 53 record markers carry the routing identifier in sorted query order" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const encoded = try recordQuery(arena.allocator(), .{ .max_items = 2, .cursor = .{ .identifier = "blue + green", .name = "demo.example.", .record_type = "A" } });
    try std.testing.expectEqualStrings("identifier=blue%20%2B%20green&maxitems=2&name=demo.example.&type=A", encoded);
}
test "Route 53 aliases can omit values and TTL" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try xml.root(a, "<r><Name>www.example.</Name><Type>A</Type><AliasTarget><DNSName>lb.example.</DNSName></AliasTarget></r>", "r");
    const record = try parseRecord(a, root);
    try std.testing.expectEqualStrings("lb.example.", record.alias_dns_name orelse return error.MissingAlias);
    try std.testing.expect(record.ttl == null and record.values.len == 0);
}

test "Route 53 tag paths normalize zones and reject path separators" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/2013-04-01/tags/hostedzone/Z1", try tagPath(a, .{ .hostedzone = "/hostedzone/Z1" }));
    try std.testing.expectEqualStrings("/2013-04-01/tags/healthcheck/abc-123", try tagPath(a, .{ .healthcheck = "abc-123" }));
    try std.testing.expectError(error.InvalidHealthCheckId, tagPath(a, .{ .healthcheck = "abc/123" }));
}
