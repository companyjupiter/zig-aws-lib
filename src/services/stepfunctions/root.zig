//! Standard Step Functions state machines and executions.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const HistoryEvent = struct { id: u64, previousEventId: ?u64 = null, timestamp: f64, type: S };
pub const History = struct { events: []const HistoryEvent, nextToken: ?S = null };
pub const HistoryOptions = struct { maxResults: u32 = 100, nextToken: ?S = null, reverseOrder: bool = false };

fn historyRequest(arn: S, options: HistoryOptions) struct { executionArn: S, maxResults: u32, nextToken: ?S, reverseOrder: bool, includeExecutionData: bool } {
    return .{ .executionArn = arn, .maxResults = options.maxResults, .nextToken = options.nextToken, .reverseOrder = options.reverseOrder, .includeExecutionData = false };
}

/// Standard workflow event metadata only. Execution input and output are excluded.
pub fn getExecutionHistory(c: *Client, a: A, arn: S, options: HistoryOptions) !History {
    try checkPageSize(options.maxResults);
    const page = try c.json(a, .GetExecutionHistory, historyRequest(arn, options), History);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}

pub const Created = struct { stateMachineArn: S };
pub const Machine = struct { stateMachineArn: S, name: S, roleArn: S, definition: S, status: ?S = null };
pub const Started = struct { executionArn: S };
pub const Execution = struct { executionArn: S, stateMachineArn: S, status: S, input: ?S = null, output: ?S = null, cause: ?S = null, @"error": ?S = null };
pub const Options = struct { maxResults: u32 = 100, nextToken: ?S = null };
pub const Machines = struct { stateMachines: []const struct { stateMachineArn: S, name: S, type: S }, nextToken: ?S = null };
pub const Executions = struct { executions: []const struct { executionArn: S, name: S, status: S, stateMachineArn: S }, nextToken: ?S = null };
fn checkPageSize(size: u32) !void {
    if (size > 1000) return error.InvalidPageSize;
}
fn checkToken(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn listStateMachines(c: *Client, a: A, options: Options) !Machines {
    try checkPageSize(options.maxResults);
    const page = try c.json(a, .ListStateMachines, options, Machines);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}
/// List executions of a Standard workflow. Express workflows do not support this API.
pub fn listExecutions(c: *Client, a: A, arn: S, options: Options) !Executions {
    try checkPageSize(options.maxResults);
    const page = try c.json(a, .ListExecutions, .{ .stateMachineArn = arn, .maxResults = options.maxResults, .nextToken = options.nextToken }, Executions);
    try checkToken(options.nextToken, page.nextToken);
    return page;
}

pub fn createStateMachine(c: *Client, a: A, name: S, role: S, definition: S) !Created {
    return c.json(a, .CreateStateMachine, .{ .name = name, .roleArn = role, .definition = definition }, Created);
}
pub fn describeStateMachine(c: *Client, a: A, arn: S) !Machine {
    return c.json(a, .DescribeStateMachine, .{ .stateMachineArn = arn }, Machine);
}
pub fn deleteStateMachine(c: *Client, a: A, arn: S) !void {
    return c.json(a, .DeleteStateMachine, .{ .stateMachineArn = arn }, void);
}
fn checkInput(input: S) !void {
    if (input.len > 262144) return error.InputTooLarge;
}
pub fn startExecution(c: *Client, a: A, arn: S, input: S) !Started {
    try checkInput(input);
    return c.json(a, .StartExecution, .{ .stateMachineArn = arn, .input = input }, Started);
}
pub fn describeExecution(c: *Client, a: A, arn: S) !Execution {
    return c.json(a, .DescribeExecution, .{ .executionArn = arn }, Execution);
}
test "Step Functions input accepts exactly 256 KiB" {
    const bytes = try std.testing.allocator.alloc(u8, 262145);
    defer std.testing.allocator.free(bytes);
    try checkInput(bytes[0..262144]);
    try std.testing.expectError(error.InputTooLarge, checkInput(bytes));
}

test "Step Functions page size allows zero through 1000" {
    try checkPageSize(0);
    try checkPageSize(1000);
    try std.testing.expectError(error.InvalidPageSize, checkPageSize(1001));
}
test "Step Functions listing requires cursor progress" {
    try checkToken(null, null);
    try checkToken("a", "b");
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, checkToken("a", ""));
}

test "Step Functions history excludes payloads and preserves pagination" {
    const req = historyRequest("run", .{ .maxResults = 20, .nextToken = "more", .reverseOrder = true });
    try std.testing.expect(!req.includeExecutionData);
    try std.testing.expect(req.reverseOrder);
    try std.testing.expectEqualStrings("more", req.nextToken.?);
    try std.testing.expectEqual(20, req.maxResults);
}
