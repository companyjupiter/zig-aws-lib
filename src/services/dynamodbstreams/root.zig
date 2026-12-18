//! DynamoDB change stream inventory, signed with the DynamoDB service name.
const std = @import("std");
const api = @import("../../core/client.zig");
const S = []const u8;
const A = std.mem.Allocator;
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
