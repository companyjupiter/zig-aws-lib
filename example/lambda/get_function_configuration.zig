const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const config = try aws.lambda.getFunctionConfiguration(client, a, "zig-demo");
    std.debug.print("{s}\n", .{config.FunctionArn});
}
