const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.stepfunctions.describeStateMachine(client, a, "arn:aws:states:us-east-1:123456789012:stateMachine:zig-demo");
}
