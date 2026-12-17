const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.bedrock.converse(client, a, "amazon.nova-lite-v1:0", .{ .messages = .{.{ .role = "user", .content = .{.{ .text = "Hello" }} }} });
    if (result != .object) return error.UnexpectedModelResponse;
    std.debug.print("Response fields: {d}\n", .{result.object.count()});
}
