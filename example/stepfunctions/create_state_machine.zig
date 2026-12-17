const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.stepfunctions.createStateMachine(client, a, "zig-demo", "arn:aws:iam::123456789012:role/demo", "{\"StartAt\":\"Done\",\"States\":{\"Done\":{\"Type\":\"Succeed\"}}}");
    std.debug.print("stateMachineArn: {s}\n", .{result.stateMachineArn});
}
