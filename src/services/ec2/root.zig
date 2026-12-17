//! DescribeInstances returns one page at a time so callers can release its XML arena.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const q = @import("../../protocol/query.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;

pub const Instance = struct {
    id: S,
    state: S,
    instance_type: ?S,
    name: ?S,
    owner: ?S,
    private_ip: ?S,
    public_ip: ?S,
};
pub const Page = struct { instances: []const Instance, next_token: ?S };
pub const Options = struct { next_token: ?S = null, max_results: u16 = 100 };

pub fn describeInstances(c: *Client, a: Allocator, options: Options) !Page {
    if (options.max_results < 5 or options.max_results > 1000) return error.InvalidPageSize;
    const root = try q.send(c, a, .DescribeInstances, &.{
        .{ "MaxResults", try std.fmt.allocPrint(a, "{d}", .{options.max_results}) },
        .{ "NextToken", options.next_token },
    });
    const page = try parse(a, root);
    if (page.next_token) |next| if (std.mem.eql(u8, next, options.next_token orelse "")) return error.InvalidNextToken;
    return page;
}

fn nameTag(a: Allocator, instance: *const q.Element) !?S {
    const tags = try q.optional(instance, "tagSet") orelse return null;
    for (tags.children) |tag| {
        if (tag != .element or !q.named(tags, tag.element, "item")) continue;
        if (std.mem.eql(u8, try q.required(a, tag.element, "key"), "Name")) return q.text(a, tag.element, "value");
    }
    return null;
}

fn parse(a: Allocator, root: *const q.Element) !Page {
    const reservations = try q.child(root, "reservationSet");
    var out: std.ArrayList(Instance) = .empty;
    for (reservations.children) |res| {
        if (res != .element or !q.named(reservations, res.element, "item")) continue;
        const owner = try q.text(a, res.element, "ownerId");
        const instances = try q.child(res.element, "instancesSet");
        for (instances.children) |entry| {
            if (entry != .element or !q.named(instances, entry.element, "item")) continue;
            const item = entry.element;
            try out.append(a, .{
                .id = try q.required(a, item, "instanceId"),
                .state = try q.required(a, try q.child(item, "instanceState"), "name"),
                .instance_type = try q.text(a, item, "instanceType"),
                .name = try nameTag(a, item),
                .owner = owner,
                .private_ip = try q.text(a, item, "privateIpAddress"),
                .public_ip = try q.text(a, item, "ipAddress"),
            });
        }
    }
    const next = try q.text(a, root, "nextToken");
    return .{ .instances = out.items, .next_token = if (next == null or next.?.len == 0) null else next };
}

test "EC2 reads only complete reservations and direct instance fields" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const empty = try parse(a, try q.root(a, "<r><reservationSet/><nextToken>t&amp;+</nextToken></r>", "r"));
    try std.testing.expectEqualStrings("t&+", empty.next_token orelse return error.MissingNextToken);
    try std.testing.expectEqual(@as(usize, 0), empty.instances.len);
    const nested = try q.root(a, "<r><reservationSet><item><instancesSet><item><groupSet><instanceId>bad</instanceId></groupSet></item></instancesSet></item></reservationSet></r>", "r");
    try std.testing.expectError(error.MissingField, parse(a, nested));
}
