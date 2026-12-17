//! Lambda read operations. Project only metadata, excluding environment variables.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;

pub const Configuration = struct {
    FunctionName: S,
    FunctionArn: S,
    Runtime: ?S = null,
    MemorySize: ?u32 = null,
    Timeout: ?u32 = null,
    State: ?S = null,
};

pub const Page = struct { Functions: []const Configuration = &.{}, NextMarker: ?S = null };
pub const Options = struct { Marker: ?S = null, MaxItems: u16 = 50 };

pub fn listFunctions(c: *api.Client, a: Allocator, options: Options) !Page {
    if (options.MaxItems < 1 or options.MaxItems > 10000) return error.InvalidPageSize;
    const query = if (options.Marker) |marker|
        try std.fmt.allocPrint(a, "Marker={s}&MaxItems={d}", .{ try sig.escape(a, marker, false), options.MaxItems })
    else
        try std.fmt.allocPrint(a, "MaxItems={d}", .{options.MaxItems});
    const reply = try c.request(a, .ListFunctions, .{
        .host = try api.Operation.ListFunctions.host(a, c.region),
        .path = "/2015-03-31/functions/",
        .query = query,
    });
    const page = try json.decode(Page, a, reply.body);
    if (page.NextMarker) |next| if (next.len == 0 or std.mem.eql(u8, next, options.Marker orelse "")) return error.InvalidNextToken;
    return page;
}

pub fn getFunctionConfiguration(c: *api.Client, a: Allocator, name: S) !Configuration {
    if (name.len == 0 or name.len > 256 or std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return error.InvalidFunctionName;
    const reply = try c.request(a, .GetFunctionConfiguration, .{
        .host = try api.Operation.GetFunctionConfiguration.host(a, c.region),
        .path = try std.fmt.allocPrint(a, "/2015-03-31/functions/{s}/configuration", .{try sig.escape(a, name, false)}),
    });
    return json.decode(Configuration, a, reply.body);
}

test "Lambda metadata validates limits before transport" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var c = try api.Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer c.deinit();
    try std.testing.expectError(error.InvalidPageSize, listFunctions(&c, a, .{ .MaxItems = 10001 }));
    try std.testing.expectError(error.MissingCredentials, listFunctions(&c, a, .{ .MaxItems = 10000, .Marker = "a+/=" }));
    try std.testing.expectError(error.InvalidFunctionName, getFunctionConfiguration(&c, a, ".."));
    try std.testing.expectError(error.MissingCredentials, getFunctionConfiguration(&c, a, "demo"));
}
