//! Kinesis Data Streams, with raw bytes on both sides of the API.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Description = struct { StreamStatus: S, StreamName: S, Shards: []const struct { ShardId: S }, HasMoreShards: bool };
pub const Written = struct { ShardId: S, SequenceNumber: S };
pub const Record = struct { PartitionKey: S, SequenceNumber: S, Data: S };
pub const Page = struct { Records: []Record, NextShardIterator: ?S = null };

pub const Tag = struct { Key: S, Value: ?S = null };
pub const StreamTags = struct { Tags: []const Tag, HasMoreTags: bool };
pub const TagMap = std.json.ArrayHashMap(S);

pub fn addTagsToStream(c: *Client, a: A, name: S, tags: TagMap) !void {
    if (tags.map.count() == 0 or tags.map.count() > 200) return error.InvalidTagCount;
    return c.json(a, .AddTagsToStream, .{ .StreamName = name, .Tags = tags }, void);
}
pub fn removeTagsFromStream(c: *Client, a: A, name: S, keys: []const S) !void {
    if (keys.len == 0 or keys.len > 50) return error.InvalidTagCount;
    return c.json(a, .RemoveTagsFromStream, .{ .StreamName = name, .TagKeys = keys }, void);
}
fn validateTags(page: StreamTags, after: ?S) !void {
    if (!page.HasMoreTags) return;
    if (page.Tags.len == 0) return error.InvalidTagPage;
    const key = page.Tags[page.Tags.len - 1].Key;
    if (key.len == 0 or std.mem.eql(u8, key, after orelse "")) return error.InvalidTagPage;
}
/// Pass the final key as after while HasMoreTags is true.
pub fn listTagsForStream(c: *Client, a: A, name: S, after: ?S, limit: u32) !StreamTags {
    if (limit == 0 or limit > 50) return error.InvalidLimit;
    const page = try c.json(a, .ListTagsForStream, .{ .StreamName = name, .ExclusiveStartTagKey = after, .Limit = limit }, StreamTags);
    try validateTags(page, after);
    return page;
}

pub const Streams = struct { StreamNames: []const S, HasMoreStreams: bool };
pub const Consumer = struct { ConsumerName: S, ConsumerARN: S, ConsumerStatus: S, ConsumerCreationTimestamp: f64, StreamARN: ?S = null };
pub const Consumers = struct { Consumers: []const Consumer = &.{}, NextToken: ?S = null };
pub const ConsumerOptions = struct { StreamARN: S, NextToken: ?S = null, MaxResults: u32 = 100 };
fn validateConsumer(name: S) !void {
    if (name.len == 0 or name.len > 128) return error.InvalidConsumerName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_.-", ch) == null) return error.InvalidConsumerName;
}
pub fn registerStreamConsumer(c: *Client, a: A, stream_arn: S, name: S) !Consumer {
    try validateConsumer(name);
    const result = try c.json(a, .RegisterStreamConsumer, .{ .StreamARN = stream_arn, .ConsumerName = name }, struct { Consumer: Consumer });
    return result.Consumer;
}
pub fn listStreamConsumers(c: *Client, a: A, options: ConsumerOptions) !Consumers {
    if (options.MaxResults == 0 or options.MaxResults > 10000) return error.InvalidLimit;
    const page = try c.json(a, .ListStreamConsumers, options, Consumers);
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, options.NextToken orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn describeStreamConsumer(c: *Client, a: A, consumer_arn: S) !Consumer {
    const result = try c.json(a, .DescribeStreamConsumer, .{ .ConsumerARN = consumer_arn }, struct { ConsumerDescription: Consumer });
    return result.ConsumerDescription;
}
pub fn deregisterStreamConsumer(c: *Client, a: A, consumer_arn: S) !void {
    return c.json(a, .DeregisterStreamConsumer, .{ .ConsumerARN = consumer_arn }, void);
}
pub const Summary = struct { StreamName: S, StreamARN: S, StreamStatus: S, RetentionPeriodHours: u32, OpenShardCount: u32 };
pub const Shards = struct { Shards: []const struct { ShardId: S } = &.{}, NextToken: ?S = null };

fn validateStreams(page: Streams, previous: ?S) !void {
    if (!page.HasMoreStreams) return;
    if (page.StreamNames.len == 0) return error.InvalidStreamPage;
    const last = page.StreamNames[page.StreamNames.len - 1];
    if (std.mem.eql(u8, last, previous orelse "")) return error.InvalidStreamPage;
}
/// Pass the last stream name as after when HasMoreStreams is true.
pub fn listStreams(c: *Client, a: A, after: ?S, limit: u32) !Streams {
    if (limit == 0 or limit > 10000) return error.InvalidLimit;
    const page = try c.json(a, .ListStreams, .{ .ExclusiveStartStreamName = after, .Limit = limit }, Streams);
    try validateStreams(page, after);
    return page;
}
pub fn describeStreamSummary(c: *Client, a: A, name: S) !Summary {
    return (try c.json(a, .DescribeStreamSummary, .{ .StreamName = name }, struct { StreamDescriptionSummary: Summary })).StreamDescriptionSummary;
}
pub const ShardCursor = union(enum) { stream: S, token: S };
pub fn listShards(c: *Client, a: A, cursor: ShardCursor) !Shards {
    const page = switch (cursor) {
        .stream => |name| try c.json(a, .ListShards, .{ .StreamName = name }, Shards),
        .token => |token| try c.json(a, .ListShards, .{ .NextToken = token }, Shards),
    };
    if (page.NextToken) |next| if (next.len == 0 or (cursor == .token and std.mem.eql(u8, next, cursor.token))) return error.InvalidNextToken;
    return page;
}

pub fn createStream(c: *Client, a: A, name: S, count: u32) !void {
    if (count == 0) return error.InvalidShardCount;
    return c.json(a, .CreateStream, .{ .StreamName = name, .ShardCount = count }, void);
}
pub fn describeStream(c: *Client, a: A, name: S) !Description {
    return describeStreamPage(c, a, name, .{});
}

pub const DescribeOptions = struct {
    ExclusiveStartShardId: ?S = null,
    Limit: ?u32 = null,
};

/// When HasMoreShards is true, use the last ShardId as the next ExclusiveStartShardId.
pub fn describeStreamPage(c: *Client, a: A, name: S, options: DescribeOptions) !Description {
    if (options.Limit) |limit| if (limit == 0 or limit > 10000) return error.InvalidLimit;
    if (options.ExclusiveStartShardId) |id| if (id.len == 0 or id.len > 128) return error.InvalidShardId;
    const response = try c.json(a, .DescribeStream, .{
        .StreamName = name,
        .ExclusiveStartShardId = options.ExclusiveStartShardId,
        .Limit = options.Limit,
    }, struct { StreamDescription: Description });
    try validatePage(response.StreamDescription, options.ExclusiveStartShardId);
    return response.StreamDescription;
}

fn validatePage(page: Description, previous: ?S) !void {
    if (page.HasMoreShards and page.Shards.len == 0) return error.InvalidShardPage;
    for (page.Shards) |shard| {
        if (shard.ShardId.len == 0 or shard.ShardId.len > 128) return error.InvalidShardPage;
        if (previous) |id| if (std.mem.eql(u8, shard.ShardId, id)) return error.InvalidShardPage;
    }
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
pub const BatchRecord = struct { PartitionKey: S, Data: S };
pub const RecordResult = struct { SequenceNumber: ?S = null, ShardId: ?S = null, ErrorCode: ?S = null, ErrorMessage: ?S = null };
pub const WriteBatch = struct { Records: []const RecordResult, FailedRecordCount: ?u32 = null };
fn validateBatchSize(count: usize) !void {
    if (count == 0 or count > 500) return error.InvalidBatchSize;
}
fn validateResults(batch: WriteBatch, expected: usize) !void {
    if (batch.Records.len != expected) return error.InvalidRecordResults;
    var failed: u32 = 0;
    for (batch.Records) |record| {
        if (record.ErrorCode != null) {
            failed += 1;
        } else if (record.SequenceNumber == null or record.ShardId == null) return error.InvalidRecordResults;
    }
    if (batch.FailedRecordCount) |count| if (count != failed) return error.InvalidRecordResults;
}
/// Data contains raw bytes. Match response entries by index before retrying failed records.
pub fn putRecords(c: *Client, a: A, name: S, records: []const BatchRecord) !WriteBatch {
    try validateBatchSize(records.len);
    const wire = try a.alloc(BatchRecord, records.len);
    defer a.free(wire);
    var total: usize = 0;
    for (records, wire) |record, *entry| {
        const chars = try std.unicode.utf8CountCodepoints(record.PartitionKey);
        if (chars == 0 or chars > 256) return error.InvalidPartitionKey;
        total += record.PartitionKey.len + record.Data.len;
        if (total > 10 * 1024 * 1024) return error.BatchTooLarge;
        entry.* = .{ .PartitionKey = record.PartitionKey, .Data = try encode(a, record.Data) };
    }
    const result = try c.json(a, .PutRecords, .{ .StreamName = name, .Records = wire }, WriteBatch);
    try validateResults(result, records.len);
    return result;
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

test "Kinesis DescribeStream validates limits before transport" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var c = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer c.deinit();
    for ([_]u32{ 0, 10001 }) |n| try std.testing.expectError(error.InvalidLimit, describeStreamPage(&c, a, "demo", .{ .Limit = n }));
    for ([_]u32{ 1, 10000 }) |n| try std.testing.expectError(error.MissingCredentials, describeStreamPage(&c, a, "demo", .{ .Limit = n }));
    try std.testing.expectError(error.InvalidShardId, describeStreamPage(&c, a, "demo", .{ .ExclusiveStartShardId = "" }));
}

test "Kinesis shard pages must advance past the exclusive cursor" {
    var page = Description{ .StreamName = "demo", .StreamStatus = "ACTIVE", .HasMoreShards = true, .Shards = &.{} };
    try std.testing.expectError(error.InvalidShardPage, validatePage(page, null));
    page.Shards = &.{.{ .ShardId = "" }};
    try std.testing.expectError(error.InvalidShardPage, validatePage(page, null));
    page.Shards = &.{.{ .ShardId = "shard-A" }};
    try std.testing.expectError(error.InvalidShardPage, validatePage(page, "shard-A"));
    try validatePage(page, null);
    page.Shards = &.{};
    page.HasMoreShards = false;
    try validatePage(page, "shard-A");
}

test "Kinesis stream pages must advance the last name" {
    const page = Streams{ .StreamNames = &.{"jobs"}, .HasMoreStreams = true };
    try validateStreams(page, null);
    try std.testing.expectError(error.InvalidStreamPage, validateStreams(page, "jobs"));
    try std.testing.expectError(error.InvalidStreamPage, validateStreams(.{ .StreamNames = &.{}, .HasMoreStreams = true }, null));
}

test "Kinesis tag pages require a fresh final key" {
    const page = StreamTags{ .Tags = &.{.{ .Key = "team" }}, .HasMoreTags = true };
    try validateTags(page, "env");
    try validateTags(.{ .Tags = &.{}, .HasMoreTags = false }, null);
    try std.testing.expectError(error.InvalidTagPage, validateTags(page, "team"));
    try std.testing.expectError(error.InvalidTagPage, validateTags(.{ .Tags = &.{}, .HasMoreTags = true }, null));
}

test "Kinesis batch size is one to 500" {
    try validateBatchSize(500);
    try std.testing.expectError(error.InvalidBatchSize, validateBatchSize(501));
    try std.testing.expectError(error.InvalidBatchSize, validateBatchSize(0));
}
test "Kinesis partial results preserve entry count and failure count" {
    var batch = WriteBatch{ .Records = &.{ .{ .SequenceNumber = "1", .ShardId = "a" }, .{ .ErrorCode = "InternalFailure" } }, .FailedRecordCount = 1 };
    try validateResults(batch, 2);
    try std.testing.expectError(error.InvalidRecordResults, validateResults(batch, 1));
    batch.FailedRecordCount = 0;
    try std.testing.expectError(error.InvalidRecordResults, validateResults(batch, 2));
}

test "Kinesis consumer names allow 128 characters and no slashes" {
    const name: [129]u8 = @splat('a');
    try validateConsumer(name[0..128]);
    try validateConsumer("worker_1.2-prod");
    try std.testing.expectError(error.InvalidConsumerName, validateConsumer(&name));
    try std.testing.expectError(error.InvalidConsumerName, validateConsumer("worker/test"));
}
