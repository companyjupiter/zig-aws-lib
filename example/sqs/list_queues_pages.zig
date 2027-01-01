const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    var pages = aws.sqs.listQueuesPages(client, a, .{ .QueueNamePrefix = "jobs", .MaxResults = 10 });
    defer pages.deinit();
    while (try pages.next(arena.allocator())) |page| {
        for (page.QueueUrls) |url| std.debug.print("{s}\n", .{url});
        _ = arena.reset(.retain_capacity);
    }
}
