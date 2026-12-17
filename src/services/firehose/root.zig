//! Manage S3 delivery streams and send binary records.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Tag = struct { Key: S, Value: ?S = null };
pub const StreamTags = struct { Tags: []const Tag, HasMoreTags: bool };
pub fn tagDeliveryStream(c: *Client, a: A, name: S, tags: []const Tag) !void {
    if (tags.len == 0 or tags.len > 50) return error.InvalidTagCount;
    return c.json(a, .TagDeliveryStream, .{ .DeliveryStreamName = name, .Tags = tags }, void);
}
pub fn untagDeliveryStream(c: *Client, a: A, name: S, keys: []const S) !void {
    if (keys.len == 0 or keys.len > 50) return error.InvalidTagCount;
    return c.json(a, .UntagDeliveryStream, .{ .DeliveryStreamName = name, .TagKeys = keys }, void);
}
fn validateTags(page: StreamTags, after: ?S) !void {
    if (!page.HasMoreTags) return;
    if (page.Tags.len == 0) return error.InvalidTagPage;
    const key = page.Tags[page.Tags.len - 1].Key;
    if (key.len == 0 or std.mem.eql(u8, key, after orelse "")) return error.InvalidTagPage;
}
/// Pass the final key as after while HasMoreTags is true.
pub fn listTagsForDeliveryStream(c: *Client, a: A, name: S, after: ?S, limit: u32) !StreamTags {
    if (limit == 0 or limit > 50) return error.InvalidLimit;
    const page = try c.json(a, .ListTagsForDeliveryStream, .{ .DeliveryStreamName = name, .ExclusiveStartTagKey = after, .Limit = limit }, StreamTags);
    try validateTags(page, after);
    return page;
}

pub const S3Destination = struct { BucketARN: S, RoleARN: S, Prefix: ?S = null, CompressionFormat: ?S = null };
pub const Stream = struct { DeliveryStreamName: S, DeliveryStreamARN: S, DeliveryStreamStatus: S, DeliveryStreamType: S, VersionId: ?S = null };
pub const ListOptions = struct { Limit: ?u32 = null, ExclusiveStartDeliveryStreamName: ?S = null, DeliveryStreamType: ?S = null };
pub const Page = struct { DeliveryStreamNames: []const S, HasMoreDeliveryStreams: bool };
pub const Written = struct { RecordId: S, Encrypted: ?bool = null };
fn encode(a: A, data: S) !S {
    if (data.len > 1024000) return error.RecordTooLarge;
    const encoder = std.base64.standard.Encoder;
    return encoder.encode(try a.alloc(u8, encoder.calcSize(data.len)), data);
}
test "Firehose record size is checked before base64 encoding" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const data = try a.alloc(u8, 1024001);
    @memset(data, 0xff);
    try std.testing.expectError(error.RecordTooLarge, encode(a, data));
    try std.testing.expectEqualStrings("/w==", try encode(a, data[0..1]));
    try std.testing.expectEqual(std.base64.standard.Encoder.calcSize(1024000), (try encode(a, data[0..1024000])).len);
}

pub fn createDeliveryStream(c: *Client, a: A, name: S, destination: S3Destination) !S {
    const r = try c.json(a, .CreateDeliveryStream, .{ .DeliveryStreamName = name, .S3DestinationConfiguration = destination }, struct { DeliveryStreamARN: S });
    return r.DeliveryStreamARN;
}

pub fn describeDeliveryStream(c: *Client, a: A, name: S) !Stream {
    const r = try c.json(a, .DescribeDeliveryStream, .{ .DeliveryStreamName = name }, struct { DeliveryStreamDescription: Stream });
    return r.DeliveryStreamDescription;
}

pub fn listDeliveryStreams(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListDeliveryStreams, options, Page);
}

pub fn putRecord(c: *Client, a: A, name: S, data: S) !Written {
    return c.json(a, .FirehosePutRecord, .{ .DeliveryStreamName = name, .Record = .{ .Data = try encode(a, data) } }, Written);
}

pub fn deleteDeliveryStream(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteDeliveryStream, .{ .DeliveryStreamName = name }, void);
}

test "Firehose tag pages require a fresh final key" {
    const page = StreamTags{ .Tags = &.{.{ .Key = "team" }}, .HasMoreTags = true };
    try validateTags(page, "env");
    try validateTags(.{ .Tags = &.{}, .HasMoreTags = false }, null);
    try std.testing.expectError(error.InvalidTagPage, validateTags(page, "team"));
    try std.testing.expectError(error.InvalidTagPage, validateTags(.{ .Tags = &.{}, .HasMoreTags = true }, null));
}
