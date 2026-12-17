//! EventBridge custom buses and batch publishing.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const Allocator = std.mem.Allocator;

pub const Created = struct { EventBusArn: S };
pub const Bus = struct { Name: S, Arn: S };
pub const Entry = struct { Source: S, DetailType: S, Detail: S, EventBusName: ?S = null, Resources: ?[]const S = null };
pub const Result = struct { EventId: ?S = null, ErrorCode: ?S = null, ErrorMessage: ?S = null };
pub const Batch = struct {
    FailedEntryCount: u32,
    Entries: []const Result,
    pub fn hasFailures(self: Batch) bool {
        if (self.FailedEntryCount != 0) return true;
        for (self.Entries) |entry| {
            if (entry.ErrorCode != null or entry.EventId == null or entry.EventId.?.len == 0) return true;
        }
        return false;
    }
};

pub fn createEventBus(c: *Client, a: Allocator, name: S) !Created {
    return c.json(a, .CreateEventBus, .{ .Name = name }, Created);
}
pub fn describeEventBus(c: *Client, a: Allocator, name: S) !Bus {
    return c.json(a, .DescribeEventBus, .{ .Name = name }, Bus);
}
pub fn deleteEventBus(c: *Client, a: Allocator, name: S) !void {
    return c.json(a, .DeleteEventBus, .{ .Name = name }, void);
}
/// Inspect hasFailures() even on HTTP success. Results follow input order.
pub fn putEvents(c: *Client, a: Allocator, entries: []const Entry) !Batch {
    if (entries.len == 0 or entries.len > 10) return error.InvalidBatchSize;
    const batch = try c.json(a, .PutEvents, .{ .Entries = entries }, Batch);
    if (batch.Entries.len != entries.len) return error.InvalidEventResponse;
    return batch;
}

test "EventBridge detects failed and missing event IDs" {
    var batch = Batch{ .FailedEntryCount = 0, .Entries = &.{.{ .EventId = "id" }} };
    try std.testing.expect(!batch.hasFailures());
    batch.Entries = &.{ .{ .EventId = "id" }, .{ .ErrorCode = "InternalFailure" } };
    try std.testing.expect(batch.hasFailures());
    batch.Entries = &.{.{}};
    try std.testing.expect(batch.hasFailures());
}
