//! Kinesis Video Streams control plane.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const A = std.mem.Allocator;
const S = []const u8;
pub const Tags = std.json.ArrayHashMap(S);
pub const TagPage = struct { Tags: Tags = .{}, NextToken: ?S = null };
fn validateTagCount(count: usize) !void {
    if (count == 0 or count > 50) return error.InvalidTagCount;
}
pub fn tagStream(c: *Client, a: A, name: S, tags: Tags) !void {
    try validate(name);
    try validateTagCount(tags.map.count());
    return c.jsonAt(a, .VideoTagStream, "/tagStream", .{ .StreamName = name, .Tags = tags }, void);
}
pub fn untagStream(c: *Client, a: A, name: S, keys: []const S) !void {
    try validate(name);
    try validateTagCount(keys.len);
    return c.jsonAt(a, .VideoUntagStream, "/untagStream", .{ .StreamName = name, .TagKeyList = keys }, void);
}
pub fn listTagsForStream(c: *Client, a: A, name: S, token: ?S) !TagPage {
    try validate(name);
    const page = try c.jsonAt(a, .VideoListTagsForStream, "/listTagsForStream", .{ .StreamName = name, .NextToken = token }, TagPage);
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, token orelse "")) return error.InvalidNextToken;
    return page;
}
pub const Stream = struct { StreamName: S, StreamARN: S, Status: S, DataRetentionInHours: u32, MediaType: ?S = null };
pub const Page = struct { StreamInfoList: []const Stream = &.{}, NextToken: ?S = null };
pub const Options = struct { MaxResults: u32 = 100, NextToken: ?S = null };
pub const ApiName = enum { PUT_MEDIA, GET_MEDIA, LIST_FRAGMENTS, GET_MEDIA_FOR_FRAGMENT_LIST, GET_HLS_STREAMING_SESSION_URL, GET_DASH_STREAMING_SESSION_URL, GET_CLIP, GET_IMAGES };
fn validate(name: S) !void {
    if (name.len == 0 or name.len > 256) return error.InvalidStreamName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_.-", ch) == null) return error.InvalidStreamName;
}
pub fn listStreams(c: *Client, a: A, options: Options) !Page {
    if (options.MaxResults == 0 or options.MaxResults > 10000) return error.InvalidLimit;
    const page = try c.jsonAt(a, .VideoListStreams, "/listStreams", options, Page);
    if (page.NextToken) |next| if (std.mem.eql(u8, next, options.NextToken orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn describeStream(c: *Client, a: A, name: S) !Stream {
    try validate(name);
    return (try c.jsonAt(a, .VideoDescribeStream, "/describeStream", .{ .StreamName = name }, struct { StreamInfo: Stream })).StreamInfo;
}
pub fn getDataEndpoint(c: *Client, a: A, name: S, api: ApiName) !S {
    try validate(name);
    return (try c.jsonAt(a, .GetDataEndpoint, "/getDataEndpoint", .{ .StreamName = name, .APIName = @tagName(api) }, struct { DataEndpoint: S })).DataEndpoint;
}
test "Kinesis Video names exclude slashes and spaces" {
    try validate("hall_1-2.cam");
    for ([_]S{ "", "hall/cam", "hall cam" }) |name| try std.testing.expectError(error.InvalidStreamName, validate(name));
}

test "Kinesis Video tag count accepts one to 50" {
    try validateTagCount(1);
    try validateTagCount(50);
    try std.testing.expectError(error.InvalidTagCount, validateTagCount(0));
    try std.testing.expectError(error.InvalidTagCount, validateTagCount(51));
}
