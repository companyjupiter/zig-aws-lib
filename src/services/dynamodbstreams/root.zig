//! DynamoDB change stream inventory, signed with the DynamoDB service name.
const std = @import("std");
const api = @import("../../core/client.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Position = union(enum) { TRIM_HORIZON, LATEST, AT_SEQUENCE_NUMBER: S, AFTER_SEQUENCE_NUMBER: S };
pub const Change = struct {
    eventID: S,
    eventName: S,
    dynamodb: struct { SequenceNumber: S, Keys: ?std.json.Value = null, NewImage: ?std.json.Value = null, OldImage: ?std.json.Value = null, ApproximateCreationDateTime: ?f64 = null },
};
pub const Records = struct { Records: []const Change = &.{}, NextShardIterator: ?S = null };
fn checkpoint(position: Position) !?S {
    return switch (position) {
        .TRIM_HORIZON, .LATEST => null,
        .AT_SEQUENCE_NUMBER, .AFTER_SEQUENCE_NUMBER => |seq| if (seq.len == 0) error.InvalidSequenceNumber else seq,
    };
}
pub fn getShardIterator(c: *api.Client, a: A, arn: S, shard: S, position: Position) !S {
    const result = try c.json(a, .DynamoGetShardIterator, .{ .StreamArn = arn, .ShardId = shard, .ShardIteratorType = @tagName(position), .SequenceNumber = try checkpoint(position) }, struct { ShardIterator: S });
    if (result.ShardIterator.len == 0) return error.InvalidIterator;
    return result.ShardIterator;
}
fn recordLimit(n: u32) !void {
    if (n == 0 or n > 1000) return error.InvalidLimit;
}
/// An empty page can still have a continuation iterator.
pub fn getRecords(c: *api.Client, a: A, iterator: S, limit: u32) !Records {
    try recordLimit(limit);
    if (iterator.len == 0) return error.InvalidIterator;
    return c.json(a, .DynamoGetRecords, .{ .ShardIterator = iterator, .Limit = limit }, Records);
}
pub const Stream = struct { StreamArn: S, TableName: S, StreamLabel: ?S = null };
pub const Streams = struct { Streams: []const Stream = &.{}, LastEvaluatedStreamArn: ?S = null };
pub const ListOptions = struct { TableName: ?S = null, Limit: u32 = 100, ExclusiveStartStreamArn: ?S = null };
pub const DescribeOptions = struct { StreamArn: S, Limit: u32 = 100, ExclusiveStartShardId: ?S = null };
pub const Shard = struct { ShardId: S, ParentShardId: ?S = null, SequenceNumberRange: ?struct { StartingSequenceNumber: ?S = null, EndingSequenceNumber: ?S = null } = null };
pub const Description = struct { StreamArn: S, TableName: S, StreamStatus: S, StreamViewType: S, Shards: []const Shard = &.{}, LastEvaluatedShardId: ?S = null };
fn checkCursor(previous: ?S, next: ?S) !void {
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, previous orelse "")) return error.InvalidNextToken;
}
pub fn listStreams(c: *api.Client, a: A, options: ListOptions) !Streams {
    if (options.Limit == 0) return error.InvalidLimit;
    const page = try c.json(a, .DynamoListStreams, options, Streams);
    try checkCursor(options.ExclusiveStartStreamArn, page.LastEvaluatedStreamArn);
    return page;
}
pub fn describeStream(c: *api.Client, a: A, options: DescribeOptions) !Description {
    if (options.Limit == 0) return error.InvalidLimit;
    const result = try c.json(a, .DynamoDescribeStream, options, struct { StreamDescription: Description });
    try checkCursor(options.ExclusiveStartShardId, result.StreamDescription.LastEvaluatedShardId);
    return result.StreamDescription;
}
test "DynamoDB Streams cursors reject repeated keys" {
    try checkCursor("a", "b");
    try std.testing.expectError(error.InvalidNextToken, checkCursor("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkCursor(null, ""));
}
test "DynamoDB Streams uses its own regional endpoint and DynamoDB signing" {
    const op = api.Operation.DynamoListStreams;
    const a = std.testing.allocator;
    const host = try op.host(a, "us-east-1");
    defer a.free(host);
    try std.testing.expectEqualStrings("streams.dynamodb.us-east-1.amazonaws.com", host);
    try std.testing.expectEqualStrings("dynamodb", op.service());
    try std.testing.expectEqualStrings("DynamoDBStreams_20120810.ListStreams", op.target().?);
}

test "DynamoDB Streams checkpoints require a sequence number" {
    try std.testing.expect(try checkpoint(.LATEST) == null);
    try std.testing.expectEqualStrings("123", (try checkpoint(.{ .AFTER_SEQUENCE_NUMBER = "123" })).?);
    try std.testing.expectError(error.InvalidSequenceNumber, checkpoint(.{ .AT_SEQUENCE_NUMBER = "" }));
}
test "DynamoDB Streams record limit includes 1000" {
    try recordLimit(1000);
    try std.testing.expectError(error.InvalidLimit, recordLimit(1001));
    try std.testing.expectError(error.InvalidLimit, recordLimit(0));
}
