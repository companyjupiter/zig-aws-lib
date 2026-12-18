const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Voice = struct { Id: S, LanguageCode: S, SupportedEngines: []const S = &.{} };
pub const Lexicon = struct { Name: S, Attributes: struct { LanguageCode: S, LexemesCount: ?u32 = null } };
pub const Voices = struct { Voices: []const Voice = &.{}, NextToken: ?S = null };
pub const Lexicons = struct { Lexicons: []const Lexicon = &.{}, NextToken: ?S = null };

fn query(a: A, language: ?S, token: ?S) !S {
    const prefix = if (language) |code| try std.mem.concat(a, u8, &.{ "LanguageCode=", try sig.escape(a, code, false) }) else "";
    if (token) |next| return std.mem.concat(a, u8, &.{ prefix, if (language != null) "&NextToken=" else "NextToken=", try sig.escape(a, next, false) });
    return prefix;
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, language: ?S, token: ?S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = try query(a, language, token) });
    const page = try json.decode(T, a, reply.body);
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, token orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn describeVoices(c: *api.Client, a: A, language: ?S, token: ?S) !Voices {
    return read(c, a, .DescribeVoices, Voices, "/v1/voices", language, token);
}
pub fn listLexicons(c: *api.Client, a: A, token: ?S) !Lexicons {
    return read(c, a, .ListLexicons, Lexicons, "/v1/lexicons", null, token);
}
test "Polly signs language and opaque tokens in sorted order" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("LanguageCode=ko-KR&NextToken=a%2Fb%2B", try query(a, "ko-KR", "a/b+"));
    try std.testing.expectEqualStrings("NextToken=a%3D", try query(a, null, "a="));
    try std.testing.expectEqualStrings("", try query(a, null, null));
}
