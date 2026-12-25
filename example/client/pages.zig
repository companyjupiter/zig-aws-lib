const std = @import("std");
const aws = @import("aws");

/// Works for any list function. The names are its token fields in the request and in the result.
const TablePages = aws.Pages(aws.dynamodb.listTables, "ExclusiveStartTableName", "LastEvaluatedTableName");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    var pages = TablePages.init(client, a, .{.{ .Limit = 10 }});
    defer pages.deinit();
    while (try pages.next(arena.allocator())) |page| {
        for (page.TableNames) |name| std.debug.print("{s}\n", .{name});
        _ = arena.reset(.retain_capacity);
    }
}
