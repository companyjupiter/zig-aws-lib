//! AWS JSON 1.1. Never print the response, decoded bytes, or service error text.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;

pub const Value = union(enum) { string: S, binary: S };

const Response = struct {
    SecretString: ?S = null,
    SecretBinary: ?S = null,

    fn value(r: Response, a: std.mem.Allocator) !Value {
        if ((r.SecretString == null) == (r.SecretBinary == null)) return error.InvalidSecretResponse;
        if (r.SecretString) |v| return .{ .string = v };
        const encoded = r.SecretBinary.?;
        const decoder = std.base64.standard.Decoder;
        const buf = try a.alloc(u8, try decoder.calcSizeForSlice(encoded));
        try decoder.decode(buf, encoded);
        return .{ .binary = buf };
    }
};

/// Fetch the current version. Accepts a secret name or full ARN.
pub fn getSecretValue(client: *Client, a: std.mem.Allocator, id: S) !Value {
    if (id.len == 0 or id.len > 2048) return error.InvalidSecretId;
    const response = try client.json(a, .GetSecretValue, .{ .SecretId = id }, Response);
    return response.value(a);
}

test "secret responses select exactly one payload and decode binary bytes" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("abc", (try (Response{ .SecretString = "abc" }).value(a)).string);
    try std.testing.expectEqualStrings("\x00\xff", (try (Response{ .SecretBinary = "AP8=" }).value(a)).binary);
    try std.testing.expectError(error.InvalidSecretResponse, (Response{}).value(a));
    try std.testing.expectError(error.InvalidSecretResponse, (Response{ .SecretString = "", .SecretBinary = "" }).value(a));
}
