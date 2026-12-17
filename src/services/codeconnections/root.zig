//! Create, inspect, filter and delete connections to source providers.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

/// Specify the hosted provider or a self-managed host ARN.
pub const CreateOptions = struct {
    ConnectionName: S,
    ProviderType: ?S = null,
    HostArn: ?S = null,
    fn validate(self: CreateOptions) !void {
        const length = try std.unicode.utf8CountCodepoints(self.ConnectionName);
        if (length == 0 or length > 32) return error.InvalidConnectionName;
    }
};
pub const Connection = struct { ConnectionName: S, ConnectionArn: S, ConnectionStatus: S, ProviderType: ?S = null, OwnerAccountId: ?S = null, HostArn: ?S = null };
pub const Page = struct { Connections: []const Connection = &.{}, NextToken: ?S = null };
pub const ListOptions = struct {
    ProviderTypeFilter: ?S = null,
    HostArnFilter: ?S = null,
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: ListOptions) !void {
        if (self.MaxResults) |n| if (n > 100) return error.InvalidPageSize;
    }
};
test "CodeConnections names accept up to 32 Unicode characters" {
    const full = "012345678901234567890123456789연결";
    try (CreateOptions{ .ConnectionName = full, .ProviderType = "GitHub" }).validate();
    try std.testing.expectError(error.InvalidConnectionName, (CreateOptions{ .ConnectionName = full ++ "a" }).validate());
    try std.testing.expectError(error.InvalidConnectionName, (CreateOptions{ .ConnectionName = "" }).validate());
}
test "CodeConnections page limit accepts 100" {
    try (ListOptions{}).validate();
    try (ListOptions{ .MaxResults = 100 }).validate();
    try std.testing.expectError(error.InvalidPageSize, (ListOptions{ .MaxResults = 101 }).validate());
}

pub fn createConnection(c: *Client, a: A, input: CreateOptions) !S {
    try input.validate();
    const r = try c.json(a, .CreateConnection, input, struct { ConnectionArn: S });
    return r.ConnectionArn;
}

pub fn getConnection(c: *Client, a: A, arn: S) !Connection {
    const r = try c.json(a, .GetConnection, .{ .ConnectionArn = arn }, struct { Connection: Connection });
    return r.Connection;
}

pub fn listConnections(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    return c.json(a, .ListConnections, options, Page);
}

pub fn deleteConnection(c: *Client, a: A, arn: S) !void {
    return c.json(a, .DeleteConnection, .{ .ConnectionArn = arn }, void);
}
