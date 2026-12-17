//! Create, get, list, update and delete Textract query adapters.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const CreateOptions = struct { AdapterName: S, Description: ?S = null, ClientRequestToken: ?S = null };
pub const UpdateOptions = struct { AdapterId: S, AdapterName: ?S = null, Description: ?S = null, AutoUpdate: ?S = null };
pub const Adapter = struct { AdapterName: S, AdapterId: S, Description: ?S = null, FeatureTypes: []const S = &.{}, AutoUpdate: ?S = null, CreationTime: ?f64 = null };
pub const Page = struct { Adapters: []const Adapter, NextToken: ?S = null };
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null };
fn validate(name: S) !void {
    if (name.len == 0 or name.len > 128) return error.InvalidAdapterName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidAdapterName;
}
test "Textract adapter name length and characters" {
    const name: [129]u8 = @splat('a');
    try validate(name[0..128]);
    try validate("abc_1-2");
    for ([_]S{ "", "a b", "a/b", &name }) |bad| try std.testing.expectError(error.InvalidAdapterName, validate(bad));
}

pub fn createAdapter(c: *Client, a: A, input: CreateOptions) !S {
    try validate(input.AdapterName);
    const r = try c.json(a, .CreateAdapter, .{ .AdapterName = input.AdapterName, .Description = input.Description, .ClientRequestToken = input.ClientRequestToken, .FeatureTypes = &[_]S{"QUERIES"} }, struct { AdapterId: S });
    return r.AdapterId;
}

pub fn getAdapter(c: *Client, a: A, id: S) !Adapter {
    return c.json(a, .GetAdapter, .{ .AdapterId = id }, Adapter);
}

pub fn listAdapters(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListAdapters, options, Page);
}

pub fn updateAdapter(c: *Client, a: A, input: UpdateOptions) !Adapter {
    if (input.AdapterName) |name| try validate(name);
    return c.json(a, .UpdateAdapter, input, Adapter);
}

pub fn deleteAdapter(c: *Client, a: A, id: S) !void {
    return c.json(a, .DeleteAdapter, .{ .AdapterId = id }, void);
}
