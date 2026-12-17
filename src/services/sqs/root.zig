//! Regional SQS JSON requests. Queue URLs travel in the body, never as HTTP endpoints.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const Allocator = std.mem.Allocator;

pub fn getQueueUrl(client: *Client, a: Allocator, name: S) !S {
    if (name.len == 0 or name.len > 80) return error.InvalidQueueName;
    const base = if (std.mem.endsWith(u8, name, ".fifo")) name[0 .. name.len - 5] else name;
    if (base.len == 0) return error.InvalidQueueName;
    for (base) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidQueueName;
    const result = try client.json(a, .GetQueueUrl, .{ .QueueName = name }, struct { QueueUrl: S });
    return result.QueueUrl;
}

pub const ListOptions = struct {
    QueueNamePrefix: ?S = null,
    NextToken: ?S = null,
    MaxResults: u16 = 1000,
};
pub const Page = struct { QueueUrls: []const S = &.{}, NextToken: ?S = null };

pub fn listQueues(client: *Client, a: Allocator, options: ListOptions) !Page {
    if (options.MaxResults == 0 or options.MaxResults > 1000) return error.InvalidPageSize;
    const page = try client.json(a, .ListQueues, options, Page);
    if (page.NextToken) |next| {
        if (next.len == 0 or std.mem.eql(u8, next, options.NextToken orelse "")) return error.InvalidNextToken;
    }
    return page;
}

pub const Attributes = std.json.ArrayHashMap(S);

pub fn getQueueAttributes(client: *Client, a: Allocator, url: S, names: []const S) !Attributes {
    if (url.len == 0) return error.InvalidQueueUrl;
    if (names.len == 0) return error.MissingAttributeNames;
    const result = try client.json(a, .GetQueueAttributes, .{ .QueueUrl = url, .AttributeNames = names }, struct { Attributes: Attributes = .{} });
    return result.Attributes;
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
