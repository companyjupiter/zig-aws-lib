const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    var pages = aws.ssm.describeParametersPages(client, a, .{ .MaxResults = 50 });
    defer pages.deinit();
    while (try pages.next(arena.allocator())) |page| {
        for (page.Parameters) |parameter| std.debug.print("{s} {s}\n", .{ parameter.Name, parameter.Type });
        _ = arena.reset(.retain_capacity);
    }
}
