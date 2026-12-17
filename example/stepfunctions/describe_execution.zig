const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.stepfunctions.describeExecution(client, a, "arn:aws:states:us-east-1:123456789012:execution:zig-demo:run");
    std.debug.print("executionArn: {s}\n", .{result.executionArn});
}
