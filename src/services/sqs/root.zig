//! Regional SQS JSON requests. Queue URLs travel in the body, never as HTTP endpoints.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const Pages = @import("../../core/pages.zig").Pages;
const S = []const u8;
const Allocator = std.mem.Allocator;

fn validateQueueName(name: S) !void {
    if (name.len == 0 or name.len > 80) return error.InvalidQueueName;
    const base = if (std.mem.endsWith(u8, name, ".fifo")) name[0 .. name.len - 5] else name;
    if (base.len == 0) return error.InvalidQueueName;
    for (base) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidQueueName;
}

/// Names ending in .fifo create FIFO queues. Other names create standard queues.
/// AWS may return an existing queue with matching attributes.
pub fn createQueue(client: *Client, a: Allocator, name: S) !S {
    try validateQueueName(name);
    const Result = struct { QueueUrl: S };
    const result = if (std.mem.endsWith(u8, name, ".fifo"))
        try client.json(a, .CreateQueue, .{ .QueueName = name, .Attributes = .{ .FifoQueue = "true" } }, Result)
    else
        try client.json(a, .CreateQueue, .{ .QueueName = name }, Result);
    return result.QueueUrl;
}

/// Deletion also removes any remaining messages.
pub fn deleteQueue(client: *Client, a: Allocator, url: S) !void {
    if (url.len == 0) return error.InvalidQueueUrl;
    return client.json(a, .DeleteQueue, .{ .QueueUrl = url }, void);
}

pub fn getQueueUrl(client: *Client, a: Allocator, name: S) !S {
    try validateQueueName(name);
    const result = try client.json(a, .GetQueueUrl, .{ .QueueName = name }, struct { QueueUrl: S });
    return result.QueueUrl;
}

pub const Tag = struct { key: S, value: S };
pub const Tags = std.json.ArrayHashMap(S);

fn tagMap(a: Allocator, tags: []const Tag) !Tags {
    if (tags.len == 0) return error.EmptyTags;
    var result: Tags = .{};
    errdefer result.deinit(a);
    for (tags) |tag| {
        if (tag.key.len == 0) return error.EmptyTagKey;
        if (result.map.contains(tag.key)) return error.DuplicateTagKey;
        try result.map.put(a, tag.key, tag.value);
    }
    return result;
}
/// Existing values for the supplied keys are replaced.
pub fn tagQueue(c: *Client, a: Allocator, url: S, tags: []const Tag) !void {
    if (url.len == 0) return error.InvalidQueueUrl;
    var values = try tagMap(a, tags);
    defer values.deinit(a);
    return c.json(a, .TagQueue, .{ .QueueUrl = url, .Tags = values }, void);
}
pub fn untagQueue(c: *Client, a: Allocator, url: S, keys: []const S) !void {
    if (url.len == 0) return error.InvalidQueueUrl;
    if (keys.len == 0) return error.EmptyTags;
    for (keys) |key| if (key.len == 0) return error.EmptyTagKey;
    return c.json(a, .UntagQueue, .{ .QueueUrl = url, .TagKeys = keys }, void);
}
pub fn listQueueTags(c: *Client, a: Allocator, url: S) !Tags {
    if (url.len == 0) return error.InvalidQueueUrl;
    return (try c.json(a, .ListQueueTags, .{ .QueueUrl = url }, struct { Tags: Tags = .{} })).Tags;
}

pub const ListOptions = struct {
    QueueNamePrefix: ?S = null,
    NextToken: ?S = null,
    MaxResults: u16 = 1000,
};
pub const Page = struct { QueueUrls: []const S = &.{}, NextToken: ?S = null };

fn checkQueueLimit(limit: u16) !void {
    if (limit == 0 or limit > 1000) return error.InvalidPageSize;
}
pub fn listQueues(client: *Client, a: Allocator, options: ListOptions) !Page {
    try checkQueueLimit(options.MaxResults);
    const page = try client.json(a, .ListQueues, options, Page);
    if (page.NextToken) |next| {
        if (next.len == 0 or std.mem.eql(u8, next, options.NextToken orelse "")) return error.InvalidNextToken;
    }
    return page;
}

/// Iterates over the pages of listQueues. `gpa` holds only the token. Call `deinit` when done.
pub fn listQueuesPages(client: *Client, gpa: Allocator, options: ListOptions) Pages(listQueues, "NextToken", "NextToken") {
    return .init(client, gpa, .{options});
}

pub const SourceOptions = struct { QueueUrl: S, NextToken: ?S = null, MaxResults: u16 = 1000 };
const SourcePage = struct { queueUrls: []const S, NextToken: ?S = null };
fn normalizeSources(page: SourcePage, previous: ?S) !Page {
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, previous orelse "")) return error.InvalidNextToken;
    return .{ .QueueUrls = page.queueUrls, .NextToken = page.NextToken };
}
/// Pass the dead-letter queue URL to discover queues that route failed messages to it.
pub fn listDeadLetterSourceQueues(client: *Client, a: Allocator, options: SourceOptions) !Page {
    if (options.QueueUrl.len == 0) return error.InvalidQueueUrl;
    try checkQueueLimit(options.MaxResults);
    return normalizeSources(try client.json(a, .ListDeadLetterSourceQueues, options, SourcePage), options.NextToken);
}
pub const Attributes = std.json.ArrayHashMap(S);

pub fn getQueueAttributes(client: *Client, a: Allocator, url: S, names: []const S) !Attributes {
    if (url.len == 0) return error.InvalidQueueUrl;
    if (names.len == 0) return error.MissingAttributeNames;
    const result = try client.json(a, .GetQueueAttributes, .{ .QueueUrl = url, .AttributeNames = names }, struct { Attributes: Attributes = .{} });
    return result.Attributes;
}

pub const BatchEntry = struct {
    Id: S,
    MessageBody: S,
    DelaySeconds: ?u16 = null,
    MessageGroupId: ?S = null,
    MessageDeduplicationId: ?S = null,
};
pub const BatchSent = struct { Id: S, MessageId: S, MD5OfMessageBody: S, SequenceNumber: ?S = null };
pub const BatchFailure = struct { Id: S, Code: S, SenderFault: bool, Message: ?S = null };
pub const BatchResult = struct { Successful: []const BatchSent = &.{}, Failed: []const BatchFailure = &.{} };
fn validateBatchIds(entries: anytype) !void {
    if (entries.len == 0 or entries.len > 10) return error.InvalidBatchSize;
    for (entries, 0..) |entry, i| {
        if (entry.Id.len == 0 or entry.Id.len > 80) return error.InvalidBatchId;
        for (entry.Id) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidBatchId;
        for (entries[0..i]) |prev| if (std.mem.eql(u8, prev.Id, entry.Id)) return error.DuplicateBatchId;
    }
}
fn validateBatch(url: S, entries: []const BatchEntry) !void {
    try validateBatchIds(entries);
    var total: usize = 0;
    for (entries) |entry| {
        try validateSend(.{ .QueueUrl = url, .MessageBody = entry.MessageBody, .DelaySeconds = entry.DelaySeconds, .MessageGroupId = entry.MessageGroupId, .MessageDeduplicationId = entry.MessageDeduplicationId });
        total += entry.MessageBody.len;
        if (total > 1048576) return error.InvalidBatchSize;
    }
}
/// Match responses by Id. A successful HTTP response may contain failed entries.
pub fn sendMessageBatch(client: *Client, a: Allocator, url: S, entries: []const BatchEntry) !BatchResult {
    try validateBatch(url, entries);
    return client.json(a, .SendMessageBatch, .{ .QueueUrl = url, .Entries = entries }, BatchResult);
}

pub const Send = struct {
    QueueUrl: S,
    MessageBody: S,
    DelaySeconds: ?u16 = null,
    MessageGroupId: ?S = null,
    MessageDeduplicationId: ?S = null,
};

pub const Sent = struct {
    MessageId: S,
    MD5OfMessageBody: S,
    SequenceNumber: ?S = null,
};

fn validateId(id: S) !void {
    if (id.len == 0 or id.len > 128) return error.InvalidMessageId;
    for (id) |byte| if (byte < 33 or byte > 126) return error.InvalidMessageId;
}

fn validateSend(input: Send) !void {
    if (input.QueueUrl.len == 0) return error.InvalidQueueUrl;
    const fifo = std.mem.endsWith(u8, input.QueueUrl, ".fifo");
    if (fifo and input.MessageGroupId == null) return error.MissingMessageGroup;
    if (input.DelaySeconds) |delay| if (fifo or delay > 900) return error.InvalidDelay;
    if (input.MessageGroupId) |group| try validateId(group);
    if (input.MessageDeduplicationId) |dedup| {
        if (!fifo) return error.InvalidDeduplicationId;
        try validateId(dedup);
    }
    const body = input.MessageBody;
    if (body.len == 0 or body.len > 1024 * 1024) return error.InvalidMessageSize;
    const view = std.unicode.Utf8View.init(body) catch return error.InvalidMessageContents;
    var chars = view.iterator();
    while (chars.nextCodepoint()) |ch| switch (ch) {
        9, 10, 13, 0x20...0xd7ff, 0xe000...0xfffd, 0x10000...0x10ffff => {},
        else => return error.InvalidMessageContents,
    };
}

pub fn sendMessage(client: *Client, a: Allocator, input: Send) !Sent {
    try validateSend(input);
    return client.json(a, .SendMessage, input, Sent);
}

pub const Receive = struct {
    QueueUrl: S,
    MaxNumberOfMessages: u8 = 1,
    WaitTimeSeconds: ?u8 = null,
    VisibilityTimeout: ?u16 = null,
    ReceiveRequestAttemptId: ?S = null,
};
pub const Message = struct {
    MessageId: S,
    ReceiptHandle: S,
    Body: S,
    MD5OfBody: S,
};
const Received = struct { Messages: []const Message = &.{} };

fn validateReceive(input: Receive) !void {
    if (input.QueueUrl.len == 0) return error.InvalidQueueUrl;
    if (input.MaxNumberOfMessages == 0 or input.MaxNumberOfMessages > 10) return error.InvalidMessageCount;
    if (input.WaitTimeSeconds) |wait| if (wait > 20) return error.InvalidWaitTime;
    if (input.VisibilityTimeout) |seconds| try validateVisibility(seconds);
    if (input.ReceiveRequestAttemptId) |id| {
        if (!std.mem.endsWith(u8, input.QueueUrl, ".fifo")) return error.InvalidAttemptId;
        try validateId(id);
    }
}

fn validateVisibility(seconds: u16) !void {
    if (seconds > 43200) return error.InvalidVisibilityTimeout;
}

pub const PollResult = enum { empty, processed, retry };
pub const Handler = *const fn (Allocator, Message) anyerror!void;
/// Handles at most one message. The handler must copy anything kept after return.
/// Handler errors leave the message for redelivery. Transport and delete errors propagate.
/// Use a freeing allocator for gpa. One arena is released after every poll.
pub fn processOne(client: *Client, gpa: Allocator, input: Receive, handler: Handler) !PollResult {
    if (input.MaxNumberOfMessages != 1) return error.InvalidMessageCount;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const batch = try receiveMessage(client, a, input);
    if (batch.len == 0) return .empty;
    if (batch.len != 1) return error.UnexpectedMessageCount;
    return dispatch(client, a, input.QueueUrl, batch[0], handler);
}
fn dispatch(client: *Client, a: Allocator, url: S, message: Message, handler: Handler) !PollResult {
    handler(a, message) catch return .retry;
    try deleteMessage(client, a, url, message.ReceiptHandle);
    return .processed;
}
pub fn receiveMessage(client: *Client, a: Allocator, input: Receive) ![]const Message {
    try validateReceive(input);
    const result = try client.json(a, .ReceiveMessage, input, Received);
    return result.Messages;
}

fn checkReceipt(url: S, receipt: S) !void {
    if (url.len == 0) return error.InvalidQueueUrl;
    if (receipt.len == 0) return error.InvalidReceiptHandle;
}

pub const DeleteEntry = struct { Id: S, ReceiptHandle: S };
pub const DeleteResult = struct { Successful: []const struct { Id: S } = &.{}, Failed: []const BatchFailure = &.{} };
fn validateDeletes(url: S, entries: []const DeleteEntry) !void {
    try validateBatchIds(entries);
    for (entries) |entry| try checkReceipt(url, entry.ReceiptHandle);
}
/// Use fresh receipt handles and inspect Failed even on HTTP success.
pub fn deleteMessageBatch(client: *Client, a: Allocator, url: S, entries: []const DeleteEntry) !DeleteResult {
    try validateDeletes(url, entries);
    return client.json(a, .DeleteMessageBatch, .{ .QueueUrl = url, .Entries = entries }, DeleteResult);
}

/// Use the receipt handle from the latest successful receive, not the message ID.
pub fn deleteMessage(client: *Client, a: Allocator, url: S, receipt: S) !void {
    try checkReceipt(url, receipt);
    return client.json(a, .DeleteMessage, .{ .QueueUrl = url, .ReceiptHandle = receipt }, void);
}

pub fn changeMessageVisibility(client: *Client, a: Allocator, url: S, receipt: S, seconds: u16) !void {
    try checkReceipt(url, receipt);
    try validateVisibility(seconds);
    return client.json(a, .ChangeMessageVisibility, .{ .QueueUrl = url, .ReceiptHandle = receipt, .VisibilityTimeout = seconds }, void);
}

test "SQS queue discovery validates names and page sizes before signing" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    try std.testing.expectError(error.InvalidQueueName, getQueueUrl(&client, a, "bad/name"));
    try std.testing.expectError(error.MissingCredentials, getQueueUrl(&client, a, "jobs.fifo"));
    try std.testing.expectError(error.InvalidPageSize, listQueues(&client, a, .{ .MaxResults = 1001 }));
    try std.testing.expectError(error.MissingCredentials, listQueues(&client, a, .{}));
    try std.testing.expectError(error.MissingAttributeNames, getQueueAttributes(&client, a, "queue", &.{}));
}

test "SQS send enforces body characters and delay limits" {
    var input = Send{ .QueueUrl = "jobs", .MessageBody = "안녕\t🚀", .DelaySeconds = 900 };
    try validateSend(input);
    input.DelaySeconds = 901;
    try std.testing.expectError(error.InvalidDelay, validateSend(input));
    input.DelaySeconds = null;
    for ([_]S{ "\x00", "\xff", "\u{ffff}" }) |bad| {
        input.MessageBody = bad;
        try std.testing.expectError(error.InvalidMessageContents, validateSend(input));
    }
    input.MessageBody = "";
    try std.testing.expectError(error.InvalidMessageSize, validateSend(input));
}

test "SQS FIFO requires a group and rejects per-message delay" {
    var input = Send{ .QueueUrl = "jobs.fifo", .MessageBody = "job" };
    try std.testing.expectError(error.MissingMessageGroup, validateSend(input));
    const long: [129]u8 = @splat(97);
    input.MessageGroupId = &long;
    try std.testing.expectError(error.InvalidMessageId, validateSend(input));
    input.MessageGroupId = long[0..128];
    input.MessageDeduplicationId = "job-42";
    try validateSend(input);
    input.DelaySeconds = 0;
    try std.testing.expectError(error.InvalidDelay, validateSend(input));
}

test "SQS receive validates long polls and accepts empty pages" {
    var input = Receive{ .QueueUrl = "jobs", .WaitTimeSeconds = 20, .MaxNumberOfMessages = 10 };
    try validateReceive(input);
    input.WaitTimeSeconds = 21;
    try std.testing.expectError(error.InvalidWaitTime, validateReceive(input));
    input.WaitTimeSeconds = null;
    input.MaxNumberOfMessages = 11;
    try std.testing.expectError(error.InvalidMessageCount, validateReceive(input));
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const page = try @import("../../protocol/json.zig").decode(Received, arena.allocator(), "{}");
    try std.testing.expectEqual(0, page.Messages.len);
}

test "SQS receipts and visibility limits are checked before transport" {
    try checkReceipt("queue", "handle");
    try std.testing.expectError(error.InvalidReceiptHandle, checkReceipt("queue", ""));
    try std.testing.expectError(error.InvalidQueueUrl, checkReceipt("", "handle"));
    try validateVisibility(0);
    try validateVisibility(43200);
    try std.testing.expectError(error.InvalidVisibilityTimeout, validateVisibility(43201));
}

test "SQS creation counts the FIFO suffix within the 80 byte name limit" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    try std.testing.expectError(error.MissingCredentials, createQueue(&client, a, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" ++ ".fifo"));
    try std.testing.expectError(error.MissingCredentials, createQueue(&client, a, "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"));
    for ([_]S{ "", ".fifo", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" ++ ".fifo", "bad.queue", "a/b" }) |invalid| try std.testing.expectError(error.InvalidQueueName, createQueue(&client, a, invalid));
    try std.testing.expectError(error.InvalidQueueUrl, deleteQueue(&client, a, ""));
    try std.testing.expectError(error.MissingCredentials, deleteQueue(&client, a, "queue"));
}

test "SQS tags keep case and reject duplicate keys" {
    const a = std.testing.allocator;
    const tag = Tag{ .key = "team", .value = "demo" };
    try std.testing.expectError(error.DuplicateTagKey, tagMap(a, &.{ tag, tag }));
    var values = try tagMap(a, &.{ tag, .{ .key = "Team", .value = "" } });
    defer values.deinit(a);
    try std.testing.expectEqualStrings("demo", values.map.get("team").?);
    try std.testing.expectEqualStrings("", values.map.get("Team").?);
}

test "SQS batch IDs must be unique and valid" {
    const first = BatchEntry{ .Id = "a-1", .MessageBody = "hello" };
    try validateBatch("jobs", &.{ first, .{ .Id = "b_2", .MessageBody = "world" } });
    try std.testing.expectError(error.DuplicateBatchId, validateBatch("jobs", &.{ first, first }));
    try std.testing.expectError(error.InvalidBatchId, validateBatch("jobs", &.{.{ .Id = "a.b", .MessageBody = "hello" }}));
    try std.testing.expectError(error.InvalidBatchSize, validateBatch("jobs", &.{}));
    try std.testing.expectError(error.MissingMessageGroup, validateBatch("jobs.fifo", &.{first}));
}

test "SQS batch deletion validates every receipt" {
    const ok = DeleteEntry{ .Id = "a", .ReceiptHandle = "first" };
    try validateDeletes("jobs", &.{ok});
    try std.testing.expectError(error.InvalidReceiptHandle, validateDeletes("jobs", &.{ ok, .{ .Id = "b", .ReceiptHandle = "" } }));
    try std.testing.expectError(error.DuplicateBatchId, validateDeletes("jobs", &.{ ok, ok }));
    try std.testing.expectError(error.InvalidQueueUrl, validateDeletes("", &.{ok}));
}

test "SQS dead-letter source pages preserve queue URLs and advance" {
    const page = SourcePage{ .queueUrls = &.{"source"}, .NextToken = "more" };
    const result = try normalizeSources(page, null);
    try std.testing.expectEqual(1, result.QueueUrls.len);
    try std.testing.expectEqualStrings("source", result.QueueUrls[0]);
    try std.testing.expectEqualStrings("more", result.NextToken.?);
    try std.testing.expectError(error.InvalidNextToken, normalizeSources(page, "more"));
}

test "SQS worker never acknowledges failed processing" {
    const handlers = struct {
        fn fail(_: Allocator, _: Message) !void {
            return error.RejectedJob;
        }
        fn succeed(_: Allocator, _: Message) !void {}
    };
    const a = std.testing.allocator;
    var client = try Client.init(a, std.testing.io, "us-east-1");
    defer client.deinit();
    const message = Message{ .MessageId = "id", .ReceiptHandle = "receipt", .Body = "test", .MD5OfBody = "" };
    try std.testing.expectEqual(PollResult.retry, try dispatch(&client, a, "url", message, handlers.fail));
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    try std.testing.expectError(error.MissingCredentials, dispatch(&client, arena.allocator(), "url", message, handlers.succeed));
    for (0..1000) |_| try std.testing.expectError(error.MissingCredentials, processOne(&client, a, .{ .QueueUrl = "url" }, handlers.succeed));
}
