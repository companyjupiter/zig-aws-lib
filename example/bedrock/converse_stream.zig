const std = @import("std");
const aws = @import("aws");

/// Tool use and reasoning deltas have no text.
const Block = struct { delta: struct { text: []const u8 = "" } };

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var stream = try aws.bedrock.converseStream(client, a, "amazon.nova-lite-v1:0", .{ .messages = .{.{ .role = "user", .content = .{.{ .text = "Hello" }} }} });
    defer stream.deinit();
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    while (try stream.next(arena.allocator())) |event| {
        if (std.mem.eql(u8, event.type, "contentBlockDelta")) {
            const block = try std.json.parseFromValueLeaky(Block, arena.allocator(), event.data, .{ .ignore_unknown_fields = true });
            std.debug.print("{s}", .{block.delta.text});
        }
        _ = arena.reset(.retain_capacity);
    }
    std.debug.print("\n", .{});
}
