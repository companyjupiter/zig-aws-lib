//! AWS JSON omits unset options and allows new fields in service responses.
const std = @import("std");

pub fn encode(a: std.mem.Allocator, input: anytype) ![]u8 {
    return std.json.Stringify.valueAlloc(a, input, .{ .emit_null_optional_fields = false });
}

pub fn decode(comptime Output: type, a: std.mem.Allocator, body: []const u8) !Output {
    return std.json.parseFromSliceLeaky(Output, a, body, .{ .ignore_unknown_fields = true });
}
