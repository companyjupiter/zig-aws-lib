//! AWS Query uses an encoded POST body and a namespaced XML response.
const std = @import("std");
const api = @import("../core/client.zig");
const sig = @import("../core/sigv4.zig");
const xml = @import("xml.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;
const eq = std.mem.eql;
pub const Element = xml.Element;
pub const Field = struct { S, ?S };

pub fn send(c: *api.Client, a: Allocator, comptime op: api.Operation, fields: []const Field) !*const Element {
    const action = comptime op.action();
    const version = switch (op) {
        .DescribeAutoScalingGroups, .DescribeScheduledActions, .DescribePolicies, .DescribeScalingActivities => "2011-01-01",
        .DescribeLoadBalancers, .DescribeTargetHealth, .DescribeListeners, .DescribeTargetGroups => "2015-12-01",
        .GetTopicAttributes, .GetSubscriptionAttributes, .Subscribe, .Unsubscribe, .ListSubscriptionsByTopic, .CreateTopic, .ListTopics, .Publish, .DeleteTopic => "2010-03-31",
        .DescribeCacheParameters, .DescribeCacheParameterGroups, .DescribeCacheClusters, .DescribeReplicationGroups, .DescribeCacheSubnetGroups => "2015-02-02",
        .ListStacks, .CloudFormationDescribeStacks, .ListStackResources, .DescribeStackResource, .DescribeStackEvents => "2010-05-15",
        .ListAvailableSolutionStacks, .DescribeApplications, .DescribeApplicationVersions, .DescribeEnvironments => "2010-12-01",
        .CreateTemplate, .GetTemplate, .ListTemplates, .DeleteTemplate, .ListIdentities, .GetIdentityVerificationAttributes, .GetSendQuota => "2010-12-01",
        .RedshiftDescribeClusters, .DescribeClusterParameterGroups, .DescribeClusterSubnetGroups => "2012-12-01",
        .DescribeDBParameters, .DescribeDBParameterGroups, .DescribeDBInstances, .DescribeDBClusters, .DescribeDBSubnetGroups, .DescribeDBEngineVersions, .DescribeDBSnapshots => "2014-10-31",
        .DescribeSecurityGroups, .DescribeRegions, .DescribeAvailabilityZones, .DescribeRouteTables, .DescribeInternetGateways, .DescribeVpcs, .DescribeSubnets, .DescribeInstances => "2016-11-15",
        .AssumeRoleWithWebIdentity, .AssumeRole, .GetCallerIdentity => "2011-06-15",
        else => @compileError("Not an AWS Query operation"),
    };
    var body = std.Io.Writer.Allocating.init(a);
    try body.writer.writeAll("Action=" ++ action ++ "&Version=" ++ version);
    for (fields) |field| {
        const value = field[1] orelse continue;
        try body.writer.writeByte('&');
        try sig.writeEncoded(&body.writer, field[0], false);
        try body.writer.writeByte('=');
        try sig.writeEncoded(&body.writer, value, false);
    }
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .body = body.written() });
    return root(a, reply.body, action ++ "Response");
}

pub fn root(a: Allocator, body: S, expected: S) !*const Element {
    if (!std.unicode.utf8ValidateSlice(body)) return error.InvalidResponse;
    const doc = try xml.parse(a, body);
    if (!eq(u8, doc.root.local, expected)) return error.InvalidResponse;
    return doc.root;
}

pub fn named(parent: *const Element, item: *const Element, name: S) bool {
    return eq(u8, item.local, name) and eq(u8, parent.ns_uri, item.ns_uri);
}

pub fn optional(parent: *const Element, name: S) !?*const Element {
    var found: ?*const Element = null;
    for (parent.children) |node| {
        if (node != .element or !named(parent, node.element, name)) continue;
        if (found != null) return error.AmbiguousField;
        found = node.element;
    }
    return found;
}
pub fn child(parent: *const Element, name: S) !*const Element {
    return try optional(parent, name) orelse error.MissingField;
}
pub fn text(a: Allocator, parent: *const Element, name: S) !?S {
    const element = try optional(parent, name) orelse return null;
    for (element.children) |node| if (node != .text) return error.InvalidResponse;
    return try element.text(a);
}
pub fn required(a: Allocator, parent: *const Element, name: S) !S {
    const value = try text(a, parent, name) orelse return error.MissingField;
    if (value.len == 0) return error.MissingField;
    return value;
}

test "query response ignores nested names, rejects duplicates and invalid XML" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const doc = try root(a, "<r><group><id>wrong</id></group><id>a&amp;b</id><k/><k/></r>", "r");
    try std.testing.expectEqualStrings("a&b", try required(a, doc, "id"));
    try std.testing.expectError(error.AmbiguousField, optional(doc, "k"));
    try std.testing.expectError(error.InvalidResponse, root(a, "<other/>", "r"));
    try std.testing.expectError(error.DoctypeForbidden, root(a, "<!DOCTYPE r><r/>", "r"));
}
