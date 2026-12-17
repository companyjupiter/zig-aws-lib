//! Read-only Elastic Beanstalk deployment inventory.
const std = @import("std");
const api = @import("../../core/client.zig");
const q = @import("../../protocol/query.zig");
const S = []const u8;
const A = std.mem.Allocator;

pub const Application = struct { name: S, arn: ?S, description: ?S };
pub const Version = struct { application: S, label: S, status: ?S };
pub const Environment = struct { application: S, name: S, id: S, version: ?S, status: S, health: ?S };
pub const Options = struct { application: ?S = null, max_records: u16 = 100, next_token: ?S = null };
pub fn Page(comptime T: type) type {
    return struct { items: []const T, next_token: ?S };
}

pub fn describeApplications(c: *api.Client, a: A, name: ?S) ![]const Application {
    const doc = try q.send(c, a, .DescribeApplications, &.{.{ "ApplicationNames.member.1", name }});
    const result = try q.child(doc, "DescribeApplicationsResult");
    const list = try q.child(result, "Applications");
    var items: std.ArrayList(Application) = .empty;
    for (list.children) |entry| {
        if (entry != .element or !q.named(list, entry.element, "member")) continue;
        try items.append(a, .{ .name = try q.required(a, entry.element, "ApplicationName"), .arn = try q.text(a, entry.element, "ApplicationArn"), .description = try q.text(a, entry.element, "Description") });
    }
    return items.items;
}

pub fn describeApplicationVersions(c: *api.Client, a: A, options: Options) !Page(Version) {
    return fetch(Version, c, a, .DescribeApplicationVersions, "ApplicationVersions", options);
}
pub fn describeEnvironments(c: *api.Client, a: A, options: Options) !Page(Environment) {
    return fetch(Environment, c, a, .DescribeEnvironments, "Environments", options);
}
fn checkSize(n: u16) !void {
    if (n < 1 or n > 1000) return error.InvalidPageSize;
}
fn fetch(comptime T: type, c: *api.Client, a: A, comptime op: api.Operation, comptime tag: S, options: Options) !Page(T) {
    try checkSize(options.max_records);
    const doc = try q.send(c, a, op, &.{ .{ "ApplicationName", options.application }, .{ "MaxRecords", try std.fmt.allocPrint(a, "{d}", .{options.max_records}) }, .{ "NextToken", options.next_token } });
    const result = try q.child(doc, @tagName(op) ++ "Result");
    const next = try q.text(a, result, "NextToken");
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, options.next_token orelse "")) return error.InvalidNextToken;
    const list = try q.child(result, tag);
    var items: std.ArrayList(T) = .empty;
    for (list.children) |entry| {
        if (entry != .element or !q.named(list, entry.element, "member")) continue;
        const node = entry.element;
        if (T == Version) {
            try items.append(a, .{ .application = try q.required(a, node, "ApplicationName"), .label = try q.required(a, node, "VersionLabel"), .status = try q.text(a, node, "Status") });
        } else {
            try items.append(a, try parseEnvironment(a, node));
        }
    }
    return .{ .items = items.items, .next_token = next };
}
fn parseEnvironment(a: A, node: *const q.Element) !Environment {
    return .{ .application = try q.required(a, node, "ApplicationName"), .name = try q.required(a, node, "EnvironmentName"), .id = try q.required(a, node, "EnvironmentId"), .version = try q.text(a, node, "VersionLabel"), .status = try q.required(a, node, "Status"), .health = try q.text(a, node, "Health") };
}

test "Beanstalk page size includes 1 and 1000" {
    try checkSize(1);
    try checkSize(1000);
    try std.testing.expectError(error.InvalidPageSize, checkSize(0));
    try std.testing.expectError(error.InvalidPageSize, checkSize(1001));
}
test "Beanstalk environment can omit version and health" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const node = try q.root(a, "<member><ApplicationName>demo</ApplicationName><EnvironmentName>test</EnvironmentName><EnvironmentId>e-id</EnvironmentId><Status>Launching</Status></member>", "member");
    const env = try parseEnvironment(a, node);
    try std.testing.expect(env.version == null and env.health == null);
    try std.testing.expectEqualStrings("Launching", env.status);
}
