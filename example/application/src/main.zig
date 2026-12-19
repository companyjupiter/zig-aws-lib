const std = @import("std");
const aws = @import("aws");
const operation = @import("operation.zig");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    const named = @hasDecl(operation, "inspect");
    if (args.len < 2 or !std.mem.eql(u8, args[1], "--live")) {
        std.debug.print("Review src/operation.zig before running zig build run -- --live{s}\n", .{if (named) " QUEUE_NAME" else ""});
        return;
    }
    if (args.len != @as(usize, if (named) 3 else 2)) return error.InvalidArguments;
    var client = try aws.Client.initFromEnv(init);
    defer client.deinit();
    errdefer if (client.last_error.len > 0) {
        std.debug.print("AWS request failed ({s})\n", .{client.last_error});
    };
    if (named) {
        const seconds = try operation.inspect(&client, a, args[2]);
        std.debug.print("{s} visibility timeout is {d} seconds\n", .{ args[2], seconds });
    } else try operation.run(&client, a);
}
