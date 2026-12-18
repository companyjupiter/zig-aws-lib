//! Amazon MSK version and configuration inventory.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Options = struct { maxResults: u16 = 100, nextToken: ?S = null };
pub const Version = struct { version: S, status: S };
pub const Revision = struct { revision: u64, creationTime: ?S = null, description: ?S = null };
pub const Configuration = struct { arn: S, name: S, state: S, kafkaVersions: []const S = &.{}, latestRevision: Revision, description: ?S = null, creationTime: ?S = null };
pub const Versions = struct { kafkaVersions: []const Version = &.{}, nextToken: ?S = null };
pub const Configurations = struct { configurations: []const Configuration = &.{}, nextToken: ?S = null };
fn pageQuery(a: A, options: Options) !S {
    if (options.maxResults == 0 or options.maxResults > 100) return error.InvalidPageSize;
    if (options.nextToken) |pos| return std.fmt.allocPrint(a, "maxResults={d}&nextToken={s}", .{ options.maxResults, try sig.escape(a, pos, false) });
    return std.fmt.allocPrint(a, "maxResults={d}", .{options.maxResults});
}
fn configPath(a: A, arn: S) !S {
    if (!std.mem.startsWith(u8, arn, "arn:")) return error.InvalidConfigurationArn;
    return std.mem.concat(a, u8, &.{ "/v1/configurations/", try sig.escape(a, arn, false) });
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
fn list(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, options: Options) !T {
    const page = try read(c, a, op, T, path, try pageQuery(a, options));
    if (page.nextToken) |pos| if (pos.len == 0 or std.mem.eql(u8, pos, options.nextToken orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn listKafkaVersions(c: *api.Client, a: A, options: Options) !Versions {
    return list(c, a, .ListKafkaVersions, Versions, "/v1/kafka-versions", options);
}
pub fn listConfigurations(c: *api.Client, a: A, options: Options) !Configurations {
    return list(c, a, .ListConfigurations, Configurations, "/v1/configurations", options);
}
pub fn describeConfiguration(c: *api.Client, a: A, arn: S) !Configuration {
    return read(c, a, .DescribeConfiguration, Configuration, try configPath(a, arn), "");
}
test "MSK configuration ARNs stay within one segment" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("/v1/configurations/arn%3Aaws%3Akafka%3Aregion%3A123%3Aconfiguration%2Fa%2Fb", try configPath(a, "arn:aws:kafka:region:123:configuration/a/b"));
    try std.testing.expectError(error.InvalidConfigurationArn, configPath(a, "demo"));
}
test "MSK pagination accepts 100 and escapes tokens" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("maxResults=100&nextToken=a%2Fb%2B", try pageQuery(a, .{ .nextToken = "a/b+" }));
    try std.testing.expectError(error.InvalidPageSize, pageQuery(a, .{ .maxResults = 101 }));
}
