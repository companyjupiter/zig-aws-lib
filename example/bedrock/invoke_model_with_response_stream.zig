const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var stream = try aws.bedrock.invokeModelWithResponseStream(client, a, "amazon.nova-lite-v1:0", .{ .schemaVersion = "messages-v1", .messages = .{.{ .role = "user", .content = .{.{ .text = "Hello" }} }} });
    defer stream.deinit();
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    while (try stream.next(arena.allocator())) |event| {
        // Each model defines its own chunk format.
        if (event.data != .object) return error.UnexpectedModelResponse;
        std.debug.print("{s} fields: {d}\n", .{ event.type, event.data.object.count() });
        _ = arena.reset(.retain_capacity);
    }
}
