//! SSM JSON 1.1. Caller owns the arena and all returned parameter strings.
const std = @import("std");
const api = @import("client.zig");
const S = []const u8;
pub const Parameter = struct { Name: S, Value: S, Type: S };

pub fn getParameter(c: *api.Client, a: std.mem.Allocator, name: S, decrypt: bool) !S {
    const response = try c.json(a, .GetParameter, .{ .Name = name, .WithDecryption = decrypt }, struct { Parameter: struct { Name: S, Value: S } });
    if (!std.mem.eql(u8, response.Parameter.Name, name)) return error.InvalidParameter;
    return response.Parameter.Value;
}

pub fn getParametersByPath(c: *api.Client, a: std.mem.Allocator, path: S, decrypt: bool) ![]const Parameter {
    const Page = struct { Parameters: []const Parameter, NextToken: ?S = null };
    var params: std.ArrayList(Parameter) = .empty;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    var next: ?S = null;
    for (0..1024) |_| {
        const page = try c.json(a, .GetParametersByPath, .{ .Path = path, .Recursive = true, .WithDecryption = decrypt, .NextToken = next }, Page);
        try params.appendSlice(a, page.Parameters);
        // A filtered page may be empty and still have a continuation token.
        const token = page.NextToken orelse return params.items;
        if (token.len == 0 or (try seen.getOrPut(a, token)).found_existing) return error.InvalidNextToken;
        next = token;
    }
    return error.TooManyPages;
}
