const std = @import("std");
const aws = @import("aws");
const operation = @import("operation.zig");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    const cli = @hasDecl(operation, "runArgs");
    const named = @hasDecl(operation, "inspect");
    if (args.len < 2 or !std.mem.eql(u8, args[1], "--live")) {
        std.debug.print("Review src/operation.zig before running zig build run -- --live{s}\n", .{if (cli) operation.usage else if (named) " QUEUE_NAME" else ""});
        return;
    }
    if (args.len != @as(usize, if (cli) operation.arg_count + 2 else if (named) 3 else 2)) return error.InvalidArguments;
    if (@hasDecl(operation, "runWithRole")) return operation.runWithRole(init);
    if (@hasDecl(operation, "inspectProfile")) return operation.inspectProfile(init);
    var client = try aws.Client.initFromEnv(init);
    defer client.deinit();
    errdefer if (client.last_error.len > 0) {
        std.debug.print("AWS request failed ({s})\n", .{client.last_error});
    };
    if (cli) return operation.runArgs(&client, a, args[2..]);
    if (named) {
        const seconds = try operation.inspect(&client, a, args[2]);
        std.debug.print("{s} visibility timeout is {d} seconds\n", .{ args[2], seconds });
    } else try operation.run(&client, a);
}
