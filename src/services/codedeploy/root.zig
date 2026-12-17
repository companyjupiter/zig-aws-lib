//! Create, get, list and delete CodeDeploy applications.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Platform = enum { Server, Lambda, ECS };
pub const CreateOptions = struct { applicationName: S, computePlatform: Platform = .Server };
pub const Application = struct { applicationId: S, applicationName: S, computePlatform: S, createTime: ?f64 = null, linkedToGitHub: ?bool = null };
pub const Page = struct { applications: []const S, nextToken: ?S = null };
fn validateName(name: S) !void {
    if (name.len == 0 or name.len > 100) return error.InvalidApplicationName;
}
test "CodeDeploy application name length includes 1 and 100" {
    const name: [101]u8 = @splat('a');
    try validateName(name[0..100]);
    try validateName("a");
    try std.testing.expectError(error.InvalidApplicationName, validateName(""));
    try std.testing.expectError(error.InvalidApplicationName, validateName(&name));
}

pub fn createApplication(c: *Client, a: A, input: CreateOptions) !S {
    try validateName(input.applicationName);
    const r = try c.json(a, .CreateApplication, input, struct { applicationId: S });
    return r.applicationId;
}

pub fn getApplication(c: *Client, a: A, name: S) !Application {
    try validateName(name);
    const r = try c.json(a, .GetApplication, .{ .applicationName = name }, struct { application: Application });
    return r.application;
}

pub fn listApplications(c: *Client, a: A, token: ?S) !Page {
    return c.json(a, .ListApplications, .{ .nextToken = token }, Page);
}

pub fn deleteApplication(c: *Client, a: A, name: S) !void {
    try validateName(name);
    return c.json(a, .DeleteApplication, .{ .applicationName = name }, void);
}
