const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const arn = "arn:aws:states:us-east-1:123456789012:stateMachine:zig-demo";
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.stepfunctions.listExecutions(client, a, arn, .{ .nextToken = token });
        for (page.executions) |execution| std.debug.print("{s} {s}\n", .{ execution.name, execution.status });
        token = page.nextToken orelse break;
    }
}
