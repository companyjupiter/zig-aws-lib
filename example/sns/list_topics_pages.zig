const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    var pages = aws.sns.listTopicsPages(client, a);
    defer pages.deinit();
    while (try pages.next(arena.allocator())) |page| {
        for (page.arns) |arn| std.debug.print("{s}\n", .{arn});
        _ = arena.reset(.retain_capacity);
    }
}
