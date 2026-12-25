//! Standard SNS topics. All returned strings live in the caller's arena.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const Pages = @import("../../core/pages.zig").Pages;
const q = @import("../../protocol/query.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;

pub const Attributes = std.StringHashMapUnmanaged(S);
fn parseAttributes(a: Allocator, result: *const q.Element) !Attributes {
    var values = Attributes.empty;
    const attrs = try q.child(result, "Attributes");
    for (attrs.children) |entry| {
        if (entry != .element or !q.named(attrs, entry.element, "entry")) continue;
        const key = try q.required(a, entry.element, "key");
        if (values.contains(key)) return error.DuplicateAttribute;
        const value = try q.text(a, entry.element, "value") orelse return error.MissingField;
        try values.put(a, key, value);
    }
    return values;
}
pub fn getTopicAttributes(c: *Client, a: Allocator, arn: S) !Attributes {
    if (arn.len == 0) return error.InvalidTopicArn;
    const doc = try q.send(c, a, .GetTopicAttributes, &.{.{ "TopicArn", arn }});
    return parseAttributes(a, try q.child(doc, "GetTopicAttributesResult"));
}
pub fn getSubscriptionAttributes(c: *Client, a: Allocator, arn: S) !Attributes {
    if (!std.mem.startsWith(u8, arn, "arn:")) return error.InvalidSubscriptionArn;
    const doc = try q.send(c, a, .GetSubscriptionAttributes, &.{.{ "SubscriptionArn", arn }});
    return parseAttributes(a, try q.child(doc, "GetSubscriptionAttributesResult"));
}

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
/// Iterates over the pages of listTopics. `gpa` holds only the token. Call `deinit` when done.
pub fn listTopicsPages(c: *Client, gpa: Allocator) Pages(listTopics, null, "next_token") {
    return .init(c, gpa, .{null});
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

pub const Subscription = struct { arn: S, topic_arn: S, protocol: S, endpoint: S };
pub const Subscriptions = struct { items: []const Subscription, next_token: ?S };

/// For SQS use the queue ARN. Some protocols require confirmation before delivery.
pub fn subscribe(c: *Client, a: Allocator, topic: S, protocol: S, endpoint: S) !S {
    if (topic.len == 0) return error.InvalidTopicArn;
    if (protocol.len == 0 or endpoint.len == 0) return error.InvalidSubscription;
    if (std.mem.eql(u8, protocol, "sqs") and !std.mem.startsWith(u8, endpoint, "arn:")) return error.ExpectedQueueArn;
    const doc = try q.send(c, a, .Subscribe, &.{ .{ "TopicArn", topic }, .{ "Protocol", protocol }, .{ "Endpoint", endpoint }, .{ "ReturnSubscriptionArn", "true" } });
    return q.required(a, try q.child(doc, "SubscribeResult"), "SubscriptionArn");
}

pub fn listSubscriptionsByTopic(c: *Client, a: Allocator, topic: S, token: ?S) !Subscriptions {
    if (topic.len == 0) return error.InvalidTopicArn;
    const doc = try q.send(c, a, .ListSubscriptionsByTopic, &.{ .{ "TopicArn", topic }, .{ "NextToken", token } });
    const result = try q.child(doc, "ListSubscriptionsByTopicResult");
    var items: std.ArrayList(Subscription) = .empty;
    if (try q.optional(result, "Subscriptions")) |list| {
        for (list.children) |entry| {
            if (entry != .element or !q.named(list, entry.element, "member")) continue;
            const node = entry.element;
            try items.append(a, .{ .arn = try q.required(a, node, "SubscriptionArn"), .topic_arn = try q.required(a, node, "TopicArn"), .protocol = try q.required(a, node, "Protocol"), .endpoint = try q.required(a, node, "Endpoint") });
        }
    }
    const next = try q.text(a, result, "NextToken");
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, token orelse "")) return error.InvalidNextToken;
    return .{ .items = items.items, .next_token = next };
}

pub fn unsubscribe(c: *Client, a: Allocator, subscription_arn: S) !void {
    if (!std.mem.startsWith(u8, subscription_arn, "arn:")) return error.InvalidSubscriptionArn;
    _ = try q.send(c, a, .Unsubscribe, &.{.{ "SubscriptionArn", subscription_arn }});
}

test "SNS subscriptions distinguish queue ARNs from URLs" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    const topic = "arn:aws:sns:us-east-1:123456789012:jobs";
    try std.testing.expectError(error.ExpectedQueueArn, subscribe(&client, a, topic, "sqs", "https://sqs.us-east-1.amazonaws.com/123456789012/jobs"));
    try std.testing.expectError(error.MissingCredentials, subscribe(&client, a, topic, "sqs", "arn:aws:sqs:us-east-1:123456789012:jobs"));
    try std.testing.expectError(error.InvalidSubscriptionArn, unsubscribe(&client, a, "PendingConfirmation"));
    try std.testing.expectError(error.InvalidTopicArn, listSubscriptionsByTopic(&client, a, "", null));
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

test "SNS attribute maps preserve empty values and reject duplicates" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const item = "<entry><key>DisplayName</key><value/></entry>";
    const attrs = try parseAttributes(a, try q.root(a, "<r><Attributes>" ++ item ++ "</Attributes></r>", "r"));
    try std.testing.expectEqualStrings("", attrs.get("DisplayName").?);
    try std.testing.expectError(error.DuplicateAttribute, parseAttributes(a, try q.root(a, "<r><Attributes>" ++ item ++ item ++ "</Attributes></r>", "r")));
}
