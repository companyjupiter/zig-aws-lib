//! Standard Step Functions state machines and executions.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;
pub const Created = struct { stateMachineArn: S };
pub const Machine = struct { stateMachineArn: S, name: S, roleArn: S, definition: S, status: ?S = null };
pub const Started = struct { executionArn: S };
pub const Execution = struct { executionArn: S, stateMachineArn: S, status: S, input: ?S = null, output: ?S = null, cause: ?S = null, @"error": ?S = null };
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
