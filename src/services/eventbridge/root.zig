//! EventBridge custom buses, rules, target metadata and batch publishing.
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

pub const BusQuery = struct { NamePrefix: ?S = null, NextToken: ?S = null, Limit: ?u32 = null };
pub const BusPage = struct { EventBuses: []const Bus = &.{}, NextToken: ?S = null };
pub const RuleNameQuery = struct { TargetArn: S, EventBusName: ?S = null, NextToken: ?S = null, Limit: ?u32 = null };
pub const RuleNames = struct { RuleNames: []const S = &.{}, NextToken: ?S = null };
pub fn listEventBuses(c: *Client, a: Allocator, options: BusQuery) !BusPage {
    try validateLimit(options.Limit);
    const page = try c.json(a, .ListEventBuses, options, BusPage);
    try checkCursor(options.NextToken, page.NextToken);
    return page;
}
fn checkTarget(options: RuleNameQuery) !void {
    if (!std.mem.startsWith(u8, options.TargetArn, "arn:")) return error.InvalidTargetArn;
    try validateLimit(options.Limit);
}
pub fn listRuleNamesByTarget(c: *Client, a: Allocator, options: RuleNameQuery) !RuleNames {
    try checkTarget(options);
    const page = try c.json(a, .ListRuleNamesByTarget, options, RuleNames);
    try checkCursor(options.NextToken, page.NextToken);
    return page;
}

pub const RuleOptions = struct {
    Name: S,
    EventBusName: ?S = null,
    EventPattern: ?S = null,
    ScheduleExpression: ?S = null,
    Description: ?S = null,
    State: enum { ENABLED, DISABLED, ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS } = .DISABLED,
};
pub const Rule = struct { Name: S, Arn: S, State: S, EventPattern: ?S = null, ScheduleExpression: ?S = null, Description: ?S = null, EventBusName: ?S = null };
pub const RuleQuery = struct { NamePrefix: ?S = null, EventBusName: ?S = null, NextToken: ?S = null, Limit: ?u32 = null };
pub const RulePage = struct { Rules: []const Rule = &.{}, NextToken: ?S = null };
pub const Target = struct { Id: S, Arn: S, RoleArn: ?S = null };
pub const TargetQuery = struct { Rule: S, EventBusName: ?S = null, NextToken: ?S = null, Limit: ?u32 = null };
pub const TargetPage = struct { Targets: []const Target = &.{}, NextToken: ?S = null };

fn validateRule(name: S) !void {
    if (name.len == 0 or name.len > 64) return error.InvalidRuleName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, ".-_", ch) == null) return error.InvalidRuleName;
}
fn validateLimit(limit: ?u32) !void {
    if (limit) |size| if (size == 0 or size > 100) return error.InvalidPageSize;
}
fn checkCursor(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
/// Replaces an existing rule's configuration. New rules are disabled by default.
pub fn putRule(c: *Client, a: Allocator, input: RuleOptions) !S {
    try validateRule(input.Name);
    if (input.EventPattern == null and input.ScheduleExpression == null) return error.MissingRuleTrigger;
    const response = try c.json(a, .PutRule, input, struct { RuleArn: S });
    return response.RuleArn;
}
pub fn describeRule(c: *Client, a: Allocator, name: S, bus: ?S) !Rule {
    try validateRule(name);
    return c.json(a, .DescribeRule, .{ .Name = name, .EventBusName = bus }, Rule);
}
pub fn listRules(c: *Client, a: Allocator, options: RuleQuery) !RulePage {
    try validateLimit(options.Limit);
    const page = try c.json(a, .ListRules, options, RulePage);
    try checkCursor(options.NextToken, page.NextToken);
    return page;
}
pub fn listTargetsByRule(c: *Client, a: Allocator, options: TargetQuery) !TargetPage {
    try validateRule(options.Rule);
    try validateLimit(options.Limit);
    const page = try c.json(a, .ListTargetsByRule, options, TargetPage);
    try checkCursor(options.NextToken, page.NextToken);
    return page;
}
/// Remove all targets before deleting the rule.
pub fn deleteRule(c: *Client, a: Allocator, name: S, bus: ?S) !void {
    try validateRule(name);
    return c.json(a, .DeleteRule, .{ .Name = name, .EventBusName = bus }, void);
}

test "EventBridge rule names allow 64 characters and require a trigger" {
    const chars: [65]u8 = @splat('a');
    try validateRule(chars[0..64]);
    try std.testing.expectError(error.InvalidRuleName, validateRule(&chars));
    try std.testing.expectError(error.InvalidRuleName, validateRule("bad/name"));
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    try std.testing.expectError(error.MissingRuleTrigger, putRule(&client, std.testing.allocator, .{ .Name = "demo" }));
}
test "EventBridge rule and target pages allow 100 and require progress" {
    try validateLimit(1);
    try validateLimit(100);
    try std.testing.expectError(error.InvalidPageSize, validateLimit(101));
    try std.testing.expectError(error.InvalidPageSize, validateLimit(0));
    try checkCursor("first", "next");
    try std.testing.expectError(error.InvalidNextToken, checkCursor("same", "same"));
}

test "EventBridge detects failed and missing event IDs" {
    var batch = Batch{ .FailedEntryCount = 0, .Entries = &.{.{ .EventId = "id" }} };
    try std.testing.expect(!batch.hasFailures());
    batch.Entries = &.{ .{ .EventId = "id" }, .{ .ErrorCode = "InternalFailure" } };
    try std.testing.expect(batch.hasFailures());
    batch.Entries = &.{.{}};
    try std.testing.expect(batch.hasFailures());
}

test "EventBridge reverse lookup requires an ARN instead of a queue URL" {
    const arn = "arn:aws:sqs:us-east-1:123456789012:demo";
    try checkTarget(.{ .TargetArn = arn });
    try std.testing.expectError(error.InvalidTargetArn, checkTarget(.{ .TargetArn = "https://example.invalid/demo" }));
    try std.testing.expectError(error.InvalidPageSize, checkTarget(.{ .TargetArn = arn, .Limit = 101 }));
}
