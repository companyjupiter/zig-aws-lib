const std = @import("std");
const aws = @import("aws");

/// Finds the first item that matches a filter. Filtered pages can be empty before the last one.
pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    var pages = aws.dynamodb.scanPages(client, a, .{
        .TableName = "Example",
        .FilterExpression = "attribute_exists(email)",
        .Limit = 100,
    });
    defer pages.deinit();
    while (try pages.next(arena.allocator())) |page| {
        if (page.Items.len != 0) {
            const id = try aws.dynamodb.stringAttribute(page.Items[0], "pk") orelse return error.MissingKey;
            // Leaving the loop sends no further request.
            return std.debug.print("First match: {s}\n", .{id});
        }
        _ = arena.reset(.retain_capacity);
    }
    std.debug.print("No match\n", .{});
}
