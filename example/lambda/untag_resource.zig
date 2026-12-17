const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const function = try aws.lambda.getFunctionConfiguration(client, a, "zig-demo");
    try aws.lambda.untagResource(client, a, function.FunctionArn, &.{"team"});
    std.debug.print("Removed team from {s}\n", .{function.FunctionName});
}
