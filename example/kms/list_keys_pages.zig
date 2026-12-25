const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    var pages = aws.kms.listKeysPages(client, a, .{ .Limit = 100 });
    defer pages.deinit();
    while (try pages.next(arena.allocator())) |page| {
        for (page.Keys) |key| std.debug.print("{s}\n", .{key.KeyArn});
        _ = arena.reset(.retain_capacity);
    }
}
