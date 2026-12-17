const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.bedrock.invokeModel(client, a, "amazon.nova-lite-v1:0", .{ .schemaVersion = "messages-v1", .messages = .{.{ .role = "user", .content = .{.{ .text = "Hello" }} }} });
}
