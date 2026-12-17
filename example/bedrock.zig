const std = @import("std");
const aws = @import("aws");
const Allocator = std.mem.Allocator;

pub fn converse(client: *aws.Client, a: Allocator) !void {
    _ = try aws.bedrock.converse(client, a, "amazon.nova-lite-v1:0", .{ .messages = .{.{ .role = "user", .content = .{.{ .text = "Hello" }} }} });
}

pub fn invokeModel(client: *aws.Client, a: Allocator) !void {
    _ = try aws.bedrock.invokeModel(client, a, "amazon.nova-lite-v1:0", .{ .schemaVersion = "messages-v1", .messages = .{.{ .role = "user", .content = .{.{ .text = "Hello" }} }} });
}
