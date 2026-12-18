//! Read-only CloudFormation inventory. Each call returns one page.
const std = @import("std");
const api = @import("../../core/client.zig");
const q = @import("../../protocol/query.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const ResourceDetail = struct { resource: Resource, last_updated: S, reason: ?S };
fn parseDetail(a: A, node: *const q.Element) !ResourceDetail {
    return .{ .resource = try parseResource(a, node), .last_updated = try q.required(a, node, "LastUpdatedTimestamp"), .reason = try q.text(a, node, "ResourceStatusReason") };
}
pub fn describeStackResource(c: *api.Client, a: A, stack: S, logical_id: S) !ResourceDetail {
    if (stack.len == 0) return error.EmptyStackName;
    if (logical_id.len == 0) return error.EmptyLogicalId;
    const doc = try q.send(c, a, .DescribeStackResource, &.{ .{ "StackName", stack }, .{ "LogicalResourceId", logical_id } });
    const result = try q.child(doc, "DescribeStackResourceResult");
    return parseDetail(a, try q.child(result, "StackResourceDetail"));
}
pub const Stack = struct { name: S, id: ?S, status: S, created_at: S };
pub const Resource = struct { logical_id: S, physical_id: ?S, resource_type: S, status: S };
pub const Event = struct { id: S, stack_id: S, logical_id: ?S, status: ?S, timestamp: S };
pub fn Page(comptime T: type) type {
    return struct { items: []const T, next_token: ?S };
}

pub fn listStacks(c: *api.Client, a: A, token: ?S) !Page(Stack) {
    return fetch(Stack, c, a, .ListStacks, "StackSummaries", null, token);
}
/// Supply a name or stack ID to restrict the result to one stack.
pub fn describeStacks(c: *api.Client, a: A, name: ?S, token: ?S) !Page(Stack) {
    return fetch(Stack, c, a, .CloudFormationDescribeStacks, "Stacks", name, token);
}
pub fn listStackResources(c: *api.Client, a: A, name: S, token: ?S) !Page(Resource) {
    return fetch(Resource, c, a, .ListStackResources, "StackResourceSummaries", name, token);
}
pub fn describeStackEvents(c: *api.Client, a: A, name: S, token: ?S) !Page(Event) {
    return fetch(Event, c, a, .DescribeStackEvents, "StackEvents", name, token);
}

fn fetch(comptime T: type, c: *api.Client, a: A, comptime op: api.Operation, comptime tag: S, name: ?S, token: ?S) !Page(T) {
    if (name) |key| if (key.len == 0) return error.EmptyStackName;
    const root = try q.send(c, a, op, &.{ .{ "StackName", name }, .{ "NextToken", token } });
    const result = try q.child(root, comptime op.action() ++ "Result");
    const next = try q.text(a, result, "NextToken");
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, token orelse "")) return error.InvalidNextToken;
    const container = try q.child(result, tag);
    var items: std.ArrayList(T) = .empty;
    for (container.children) |entry| {
        if (entry != .element or !q.named(container, entry.element, "member")) continue;
        const node = entry.element;
        if (T == Stack) {
            try items.append(a, .{ .name = try q.required(a, node, "StackName"), .id = try q.text(a, node, "StackId"), .status = try q.required(a, node, "StackStatus"), .created_at = try q.required(a, node, "CreationTime") });
        } else if (T == Resource) {
            try items.append(a, try parseResource(a, node));
        } else {
            try items.append(a, .{ .id = try q.required(a, node, "EventId"), .stack_id = try q.required(a, node, "StackId"), .logical_id = try q.text(a, node, "LogicalResourceId"), .status = try q.text(a, node, "ResourceStatus"), .timestamp = try q.required(a, node, "Timestamp") });
        }
    }
    return .{ .items = items.items, .next_token = next };
}
fn parseResource(a: A, node: *const q.Element) !Resource {
    return .{ .logical_id = try q.required(a, node, "LogicalResourceId"), .physical_id = try q.text(a, node, "PhysicalResourceId"), .resource_type = try q.required(a, node, "ResourceType"), .status = try q.required(a, node, "ResourceStatus") };
}
test "CloudFormation pending resources need no physical ID" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const node = try q.root(a, "<member><LogicalResourceId>Jobs</LogicalResourceId><ResourceType>AWS::SQS::Queue</ResourceType><ResourceStatus>CREATE_IN_PROGRESS</ResourceStatus></member>", "member");
    const item = try parseResource(a, node);
    try std.testing.expect(item.physical_id == null);
    try std.testing.expectEqualStrings("Jobs", item.logical_id);
}

test "CloudFormation resource detail preserves status reasons" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try q.root(a, "<r><LogicalResourceId>Jobs</LogicalResourceId><ResourceType>AWS::SQS::Queue</ResourceType><LastUpdatedTimestamp>2026-12-01T00:00:00Z</LastUpdatedTimestamp><ResourceStatus>CREATE_FAILED</ResourceStatus><ResourceStatusReason>Quota exceeded</ResourceStatusReason></r>", "r");
    const detail = try parseDetail(a, root);
    try std.testing.expectEqualStrings("Quota exceeded", detail.reason.?);
    try std.testing.expect(detail.resource.physical_id == null);
}
