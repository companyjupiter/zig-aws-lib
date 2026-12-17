//! Manage HTTP namespaces and inspect asynchronous Cloud Map operations.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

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
    return c.json(a, .ListNamespaces, options, Page);
}

pub fn deleteNamespace(c: *Client, a: A, id: S) !S {
    const r = try c.json(a, .DeleteNamespace, .{ .Id = id }, Started);
    return r.OperationId;
}
