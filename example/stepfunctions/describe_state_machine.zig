const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.stepfunctions.describeStateMachine(client, a, "arn:aws:states:us-east-1:123456789012:stateMachine:zig-demo");
    std.debug.print("stateMachineArn: {s}\n", .{result.stateMachineArn});
}
