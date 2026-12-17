//! Create, describe, list and delete SageMaker models.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Container = struct { Image: S, ModelDataUrl: ?S = null };
pub const CreateOptions = struct { ModelName: S, PrimaryContainer: Container, ExecutionRoleArn: S, EnableNetworkIsolation: ?bool = null };
pub const Model = struct { ModelName: S, ModelArn: S, ExecutionRoleArn: ?S = null, CreationTime: ?f64 = null, EnableNetworkIsolation: ?bool = null };
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null, NameContains: ?S = null };
pub const Page = struct { Models: []const Model, NextToken: ?S = null };
fn validateName(name: S) !void {
    if (name.len == 0 or name.len > 63 or name[0] == '-' or name[name.len - 1] == '-') return error.InvalidModelName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-') return error.InvalidModelName;
}
test "SageMaker model names enforce length and hyphen placement" {
    const name: [64]u8 = @splat('a');
    try validateName(name[0..63]);
    try validateName("zig-1");
    for ([_]S{ "", "-a", "a-", "bad_name", &name }) |bad| try std.testing.expectError(error.InvalidModelName, validateName(bad));
}

pub fn createModel(c: *Client, a: A, input: CreateOptions) !S {
    try validateName(input.ModelName);
    const r = try c.json(a, .CreateModel, input, struct { ModelArn: S });
    return r.ModelArn;
}

pub fn describeModel(c: *Client, a: A, name: S) !Model {
    try validateName(name);
    return c.json(a, .DescribeModel, .{ .ModelName = name }, Model);
}

pub fn listModels(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListModels, options, Page);
}

pub fn deleteModel(c: *Client, a: A, name: S) !void {
    try validateName(name);
    return c.json(a, .DeleteModel, .{ .ModelName = name }, void);
}
