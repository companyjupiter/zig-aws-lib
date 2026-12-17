//! Create, describe, update and delete AppStream stacks.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const StackOptions = struct { Name: S, Description: ?S = null, DisplayName: ?S = null };
pub const Stack = struct { Name: S, Arn: ?S = null, DisplayName: ?S = null, Description: ?S = null, CreatedTime: ?f64 = null };
const Response = struct { Stack: Stack };
pub const DescribeOptions = struct { Names: ?[]const S = null, NextToken: ?S = null };
pub const Page = struct { Stacks: []const Stack, NextToken: ?S = null };
fn validateName(name: S) !void {
    if (name.len == 0 or name.len > 101 or !std.ascii.isAlphanumeric(name[0])) return error.InvalidStackName;
    for (name[1..]) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_' and ch != '.') return error.InvalidStackName;
}
test "AppStream stack names allow 100 characters after the initial letter or digit" {
    const name: [102]u8 = @splat('a');
    try validateName(name[0..101]);
    try validateName("1_a-b.c");
    for ([_]S{ "", "_a", "-a", "a/b", &name }) |bad| try std.testing.expectError(error.InvalidStackName, validateName(bad));
}

pub fn createStack(c: *Client, a: A, input: StackOptions) !Stack {
    try validateName(input.Name);
    const r = try c.json(a, .CreateStack, input, Response);
    return r.Stack;
}

pub fn describeStacks(c: *Client, a: A, options: DescribeOptions) !Page {
    return c.json(a, .DescribeStacks, options, Page);
}

pub fn updateStack(c: *Client, a: A, input: StackOptions) !Stack {
    try validateName(input.Name);
    const r = try c.json(a, .UpdateStack, input, Response);
    return r.Stack;
}

pub fn deleteStack(c: *Client, a: A, name: S) !void {
    try validateName(name);
    return c.json(a, .DeleteStack, .{ .Name = name }, void);
}
