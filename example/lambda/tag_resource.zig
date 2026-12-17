const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const function = try aws.lambda.getFunctionConfiguration(client, a, "zig-demo");
    try aws.lambda.tagResource(client, a, function.FunctionArn, &.{.{ .key = "team", .value = "demo" }});
    std.debug.print("Set team=demo on {s}\n", .{function.FunctionName});
}
