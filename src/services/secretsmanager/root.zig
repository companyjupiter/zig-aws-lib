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

pub const Metadata = struct { ARN: S, Name: S, RotationEnabled: ?bool = null };
pub const Options = struct { MaxResults: u32 = 50, NextToken: ?S = null };
pub const Secrets = struct { SecretList: []const Metadata = &.{}, NextToken: ?S = null };
pub const Versions = struct { Versions: []const struct { VersionId: S, VersionStages: []const S = &.{} } = &.{}, NextToken: ?S = null };

fn validatePage(options: Options) !void {
    if (options.MaxResults == 0 or options.MaxResults > 100) return error.InvalidPageSize;
}
fn checkCursor(previous: ?S, next: ?S) !void {
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, previous orelse "")) return error.InvalidNextToken;
}
pub fn listSecrets(c: *Client, a: std.mem.Allocator, options: Options) !Secrets {
    try validatePage(options);
    const page = try c.json(a, .ListSecrets, options, Secrets);
    try checkCursor(options.NextToken, page.NextToken);
    return page;
}
pub fn describeSecret(c: *Client, a: std.mem.Allocator, id: S) !Metadata {
    if (id.len == 0 or id.len > 2048) return error.InvalidSecretId;
    return c.json(a, .DescribeSecret, .{ .SecretId = id }, Metadata);
}
pub fn listSecretVersionIds(c: *Client, a: std.mem.Allocator, id: S, options: Options) !Versions {
    if (id.len == 0 or id.len > 2048) return error.InvalidSecretId;
    try validatePage(options);
    const page = try c.json(a, .ListSecretVersionIds, .{ .SecretId = id, .MaxResults = options.MaxResults, .NextToken = options.NextToken }, Versions);
    try checkCursor(options.NextToken, page.NextToken);
    return page;
}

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

test "Secrets Manager metadata pages allow up to 100 entries" {
    try validatePage(.{ .MaxResults = 100 });
    for ([_]u32{ 0, 101 }) |limit| try std.testing.expectError(error.InvalidPageSize, validatePage(.{ .MaxResults = limit }));
}
test "Secrets Manager cursors must advance" {
    try checkCursor("a", "b");
    try std.testing.expectError(error.InvalidNextToken, checkCursor("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkCursor("a", ""));
}
