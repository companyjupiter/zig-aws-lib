//! Manage HTTP namespaces and inspect asynchronous Cloud Map operations.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Service = struct { Id: S, Arn: S, Name: S, NamespaceId: ?S = null, InstanceCount: ?u32 = null };
pub const Services = struct { Services: []const Service = &.{}, NextToken: ?S = null };
pub const Instances = struct { Instances: []const struct { Id: S, Attributes: std.json.ArrayHashMap(S) = .{} } = &.{}, NextToken: ?S = null };
fn progress(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn listServices(c: *Client, a: A, namespace: S, options: ListOptions) !Services {
    try options.validate();
    const filters = .{.{ .Name = "NAMESPACE_ID", .Values = .{namespace}, .Condition = "EQ" }};
    const page = try c.json(a, .CloudMapListServices, .{ .Filters = filters, .MaxResults = options.MaxResults, .NextToken = options.NextToken }, Services);
    try progress(options.NextToken, page.NextToken);
    return page;
}
pub fn getService(c: *Client, a: A, id: S) !Service {
    return (try c.json(a, .CloudMapGetService, .{ .Id = id }, struct { Service: Service })).Service;
}
pub fn listInstances(c: *Client, a: A, service: S, options: ListOptions) !Instances {
    try options.validate();
    const page = try c.json(a, .CloudMapListInstances, .{ .ServiceId = service, .MaxResults = options.MaxResults, .NextToken = options.NextToken }, Instances);
    try progress(options.NextToken, page.NextToken);
    return page;
}
pub const CreateOptions = struct { Name: S, Description: ?S = null, CreatorRequestId: ?S = null };
const Started = struct { OperationId: S };
pub const Operation = struct { Id: S, Status: S, Type: S, ErrorMessage: ?S = null, ErrorCode: ?S = null, Targets: ?struct { NAMESPACE: ?S = null, SERVICE: ?S = null, INSTANCE: ?S = null } = null };
pub const Namespace = struct { Id: S, Arn: S, Name: S, Type: S, Description: ?S = null, ServiceCount: ?u32 = null };
pub const Page = struct { Namespaces: []const Namespace, NextToken: ?S = null };
pub const ListOptions = struct {
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: ListOptions) !void {
        if (self.MaxResults) |size| if (size == 0 or size > 100) return error.InvalidLimit;
    }
};
test "Cloud Map page accepts 1 to 100 namespaces" {
    try (ListOptions{ .MaxResults = 1 }).validate();
    try (ListOptions{ .MaxResults = 100 }).validate();
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 0 }).validate());
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 101 }).validate());
}

pub fn createHttpNamespace(c: *Client, a: A, input: CreateOptions) !S {
    const r = try c.json(a, .CreateHttpNamespace, input, Started);
    return r.OperationId;
}

pub fn getOperation(c: *Client, a: A, id: S) !Operation {
    const r = try c.json(a, .GetOperation, .{ .OperationId = id }, struct { Operation: Operation });
    return r.Operation;
}

pub fn getNamespace(c: *Client, a: A, id: S) !Namespace {
    const r = try c.json(a, .GetNamespace, .{ .Id = id }, struct { Namespace: Namespace });
    return r.Namespace;
}

pub fn listNamespaces(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    const page = try c.json(a, .ListNamespaces, options, Page);
    try progress(options.NextToken, page.NextToken);
    return page;
}

pub fn deleteNamespace(c: *Client, a: A, id: S) !S {
    const r = try c.json(a, .DeleteNamespace, .{ .Id = id }, Started);
    return r.OperationId;
}

test "Cloud Map service cursors advance" {
    try progress("a", "b");
    try std.testing.expectError(error.InvalidNextToken, progress("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, progress("a", ""));
}
