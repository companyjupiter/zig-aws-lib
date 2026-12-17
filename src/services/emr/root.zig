//! Create, describe, list and delete EMR security configurations.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Summary = struct { Name: S, CreationDateTime: f64 };
pub const Configuration = struct { Name: S, CreationDateTime: f64, SecurityConfiguration: S };
pub const Page = struct { SecurityConfigurations: []const Summary, Marker: ?S = null };
fn validate(a: A, document: S) !void {
    const trimmed = std.mem.trimStart(u8, document, " \t\r\n");
    if (trimmed.len == 0 or trimmed[0] != '{' or !try std.json.validate(a, trimmed)) return error.InvalidConfiguration;
}
test "EMR configuration must be a complete JSON object" {
    try validate(std.testing.allocator, " \n{\"key\":true}");
    for ([_]S{ "", "[]", "{}{}", "{bad}" }) |bad| try std.testing.expectError(error.InvalidConfiguration, validate(std.testing.allocator, bad));
}

pub fn createSecurityConfiguration(c: *Client, a: A, name: S, document: S) !Summary {
    try validate(a, document);
    return c.json(a, .CreateSecurityConfiguration, .{ .Name = name, .SecurityConfiguration = document }, Summary);
}

pub fn describeSecurityConfiguration(c: *Client, a: A, name: S) !Configuration {
    return c.json(a, .DescribeSecurityConfiguration, .{ .Name = name }, Configuration);
}

pub fn listSecurityConfigurations(c: *Client, a: A, marker: ?S) !Page {
    return c.json(a, .ListSecurityConfigurations, .{ .Marker = marker }, Page);
}

pub fn deleteSecurityConfiguration(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteSecurityConfiguration, .{ .Name = name }, void);
}
