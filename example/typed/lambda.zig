const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const request: aws.typed.Request(.lambda_invoke) = .{ .FunctionName = "zig-demo", .Payload = "{\"job\":7}" };
    const reply: aws.typed.Response(.lambda_invoke) = try aws.typed.call(client, a, .lambda_invoke, request);
    if (reply.FunctionError) |kind| {
        std.debug.print("{s} error: {s}\n", .{ kind, reply.Payload });
        return error.FunctionFailed;
    }
    std.debug.print("{s}\n", .{reply.Payload});
}
