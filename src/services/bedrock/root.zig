//! Non-streaming Bedrock Runtime JSON calls. Never retry inference automatically.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;

fn modelPath(a: Allocator, model_id: S, comptime action: S) !S {
    if (model_id.len == 0 or model_id.len > 2048 or std.mem.eql(u8, model_id, ".") or std.mem.eql(u8, model_id, "..")) return error.InvalidModelId;
    for (model_id) |ch| if (ch <= 32 or ch == 127) return error.InvalidModelId;
    return std.fmt.allocPrint(a, "/model/{s}/" ++ action, .{try sig.escape(a, model_id, false)});
}

pub fn converse(c: *api.Client, a: Allocator, model_id: S, request: anytype) !std.json.Value {
    return c.jsonAt(a, .Converse, try modelPath(a, model_id, "converse"), request, std.json.Value);
}

pub fn invokeModel(c: *api.Client, a: Allocator, model_id: S, request: anytype) !std.json.Value {
    return c.jsonAt(a, .InvokeModel, try modelPath(a, model_id, "invoke"), request, std.json.Value);
}

test "model ID is one path component on the wire and escaped again for signing" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const path = try modelPath(a, "example/abc:0", "converse");
    try std.testing.expectEqualStrings("/model/example%2Fabc%3A0/converse", path);
    try std.testing.expectEqualStrings("/model/example%252Fabc%253A0/converse", try sig.escape(a, path, true));
    try std.testing.expectError(error.InvalidModelId, modelPath(a, "..", "invoke"));
}
