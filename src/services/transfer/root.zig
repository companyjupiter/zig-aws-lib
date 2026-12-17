//! Create SFTP servers and describe, list and delete Transfer Family servers.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

/// Creates an SFTP server using the service default public endpoint.
pub const CreateOptions = struct { Domain: S = "S3", SecurityPolicyName: ?S = null, LoggingRole: ?S = null };
pub const Server = struct { ServerId: S, Arn: S, Domain: ?S = null, EndpointType: ?S = null, State: ?S = null, Protocols: ?[]const S = null, UserCount: ?u32 = null };
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Page = struct { Servers: []const Server, NextToken: ?S = null };
fn validateId(id: S) !void {
    if (id.len != 19 or !std.mem.startsWith(u8, id, "s-")) return error.InvalidServerId;
    for (id[2..]) |ch| if (!std.ascii.isDigit(ch) and (ch < 'a' or ch > 'f')) return error.InvalidServerId;
}
test "Transfer server IDs contain exactly 17 lowercase hexadecimal digits" {
    try validateId("s-0123456789abcdef0");
    for ([_]S{ "", "s-0123456789abcdef", "x-0123456789abcdef0", "s-0123456789abcdefG", "s-0123456789abcdefA" }) |bad| try std.testing.expectError(error.InvalidServerId, validateId(bad));
}

pub fn createServer(c: *Client, a: A, options: CreateOptions) !S {
    const r = try c.json(a, .CreateServer, .{ .Protocols = &[_]S{"SFTP"}, .Domain = options.Domain, .SecurityPolicyName = options.SecurityPolicyName, .LoggingRole = options.LoggingRole }, struct { ServerId: S });
    return r.ServerId;
}

pub fn describeServer(c: *Client, a: A, id: S) !Server {
    try validateId(id);
    const r = try c.json(a, .DescribeServer, .{ .ServerId = id }, struct { Server: Server });
    return r.Server;
}

pub fn listServers(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListServers, options, Page);
}

pub fn deleteServer(c: *Client, a: A, id: S) !void {
    try validateId(id);
    return c.json(a, .DeleteServer, .{ .ServerId = id }, void);
}
