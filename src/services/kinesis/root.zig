//! Kinesis Data Streams, with raw bytes on both sides of the API.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Description = struct { StreamStatus: S, StreamName: S, Shards: []const struct { ShardId: S }, HasMoreShards: bool };
pub const Written = struct { ShardId: S, SequenceNumber: S };
pub const Record = struct { PartitionKey: S, SequenceNumber: S, Data: S };
pub const Page = struct { Records: []Record, NextShardIterator: ?S = null };

pub fn createStream(c: *Client, a: A, name: S, count: u32) !void {
    if (count == 0) return error.InvalidShardCount;
    return c.json(a, .CreateStream, .{ .StreamName = name, .ShardCount = count }, void);
}
pub fn describeStream(c: *Client, a: A, name: S) !Description {
    const response = try c.json(a, .DescribeStream, .{ .StreamName = name }, struct { StreamDescription: Description });
    return response.StreamDescription;
}
pub fn deleteStream(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteStream, .{ .StreamName = name }, void);
}
fn encode(a: A, data: S) !S {
    const encoder = std.base64.standard.Encoder;
    return encoder.encode(try a.alloc(u8, encoder.calcSize(data.len)), data);
}
fn decode(a: A, data: S) !S {
    const decoder = std.base64.standard.Decoder;
    const bytes = try a.alloc(u8, try decoder.calcSizeForSlice(data));
    try decoder.decode(bytes, data);
    return bytes;
}
pub fn putRecord(c: *Client, a: A, name: S, key: S, data: S) !Written {
    return c.json(a, .PutRecord, .{ .StreamName = name, .PartitionKey = key, .Data = try encode(a, data) }, Written);
}
/// Start at the oldest retained record.
pub fn getShardIterator(c: *Client, a: A, name: S, shard: S) !S {
    const result = try c.json(a, .GetShardIterator, .{ .StreamName = name, .ShardId = shard, .ShardIteratorType = "TRIM_HORIZON" }, struct { ShardIterator: S });
    return result.ShardIterator;
}
pub fn getRecords(c: *Client, a: A, iterator: S, limit: u32) !Page {
    if (limit == 0 or limit > 10000) return error.InvalidLimit;
    const page = try c.json(a, .GetRecords, .{ .ShardIterator = iterator, .Limit = limit }, Page);
    for (page.Records) |*record| record.Data = try decode(a, record.Data);
    return page;
}
test "Kinesis binary record encoding uses standard padded base64" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const raw = "\xff\x00";
    try std.testing.expectEqualStrings("/wA=", try encode(a, raw));
    try std.testing.expectEqualStrings(raw, try decode(a, "/wA="));
}
