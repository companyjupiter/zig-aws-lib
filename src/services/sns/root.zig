//! Standard SNS topics. All returned strings live in the caller's arena.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const q = @import("../../protocol/query.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;

pub fn createTopic(c: *Client, a: Allocator, name: S) !S {
    if (name.len == 0 or name.len > 256) return error.InvalidTopicName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '_' and ch != '-') return error.InvalidTopicName;
    const doc = try q.send(c, a, .CreateTopic, &.{.{ "Name", name }});
    return q.required(a, try q.child(doc, "CreateTopicResult"), "TopicArn");
}

pub const Page = struct { arns: []const S, next_token: ?S };
pub fn listTopics(c: *Client, a: Allocator, token: ?S) !Page {
    const doc = try q.send(c, a, .ListTopics, &.{.{ "NextToken", token }});
    const result = try q.child(doc, "ListTopicsResult");
    var arns: std.ArrayList(S) = .empty;
    if (try q.optional(result, "Topics")) |topics| {
        for (topics.children) |item| {
            if (item != .element or !q.named(topics, item.element, "member")) continue;
            try arns.append(a, try q.required(a, item.element, "TopicArn"));
        }
    }
    const next = try q.text(a, result, "NextToken");
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, token orelse "")) return error.InvalidNextToken;
    return .{ .arns = arns.items, .next_token = next };
}

pub fn publish(c: *Client, a: Allocator, arn: S, message: S) !S {
    if (arn.len == 0) return error.InvalidTopicArn;
    if (message.len == 0 or message.len > 262144 or !std.unicode.utf8ValidateSlice(message)) return error.InvalidMessage;
    const doc = try q.send(c, a, .Publish, &.{ .{ "TopicArn", arn }, .{ "Message", message } });
    return q.required(a, try q.child(doc, "PublishResult"), "MessageId");
}

pub fn deleteTopic(c: *Client, a: Allocator, arn: S) !void {
    if (arn.len == 0) return error.InvalidTopicArn;
    _ = try q.send(c, a, .DeleteTopic, &.{.{ "TopicArn", arn }});
}

test "SNS standard topic names and message boundaries" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var c = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer c.deinit();
    const long: [257]u8 = @splat('a');
    try std.testing.expectError(error.InvalidTopicName, createTopic(&c, a, &long));
    try std.testing.expectError(error.MissingCredentials, createTopic(&c, a, long[0..256]));
    try std.testing.expectError(error.InvalidTopicName, createTopic(&c, a, "x.fifo"));
    try std.testing.expectError(error.InvalidMessage, publish(&c, a, "arn", ""));
    try std.testing.expectError(error.InvalidMessage, publish(&c, a, "arn", "\xff"));
    try std.testing.expectError(error.InvalidTopicArn, deleteTopic(&c, a, ""));
}
