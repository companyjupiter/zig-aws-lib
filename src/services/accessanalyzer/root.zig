const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Analyzer = struct { arn: S, name: S, type: S, status: S };
pub const Page = struct { analyzers: []const Analyzer, nextToken: ?S = null };
pub fn listAnalyzers(c: *api.Client, a: A, token: ?S) !Page {
    const op = api.Operation.ListAnalyzers;
    const query = if (token) |pos| try std.mem.concat(a, u8, &.{ "nextToken=", try sig.escape(a, pos, false) }) else "";
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = "/analyzer", .query = query });
    const page = try json.decode(Page, a, reply.body);
    if (page.nextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, token orelse "")) return error.InvalidNextToken;
    return page;
}
fn validateName(name: S) !void {
    if (name.len == 0 or name.len > 255) return error.InvalidAnalyzerName;
    if (!std.ascii.isAlphabetic(name[0]) and name[0] != '_') return error.InvalidAnalyzerName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_.-", ch) == null) return error.InvalidAnalyzerName;
}
pub fn getAnalyzer(c: *api.Client, a: A, name: S) !Analyzer {
    try validateName(name);
    const op = api.Operation.GetAnalyzer;
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = try std.mem.concat(a, u8, &.{ "/analyzer/", name }) });
    const result = try json.decode(struct { analyzer: Analyzer }, a, reply.body);
    if (!std.mem.eql(u8, result.analyzer.name, name)) return error.UnexpectedAnalyzer;
    return result.analyzer;
}
test "Access Analyzer names exclude path separators and leading digits" {
    try validateName("_team.1-a");
    var boundary: [256]u8 = undefined;
    @memset(&boundary, 'a');
    try validateName(boundary[0..255]);
    for ([_]S{ "", "1team", "a/b", "..", &boundary }) |name| try std.testing.expectError(error.InvalidAnalyzerName, validateName(name));
}
