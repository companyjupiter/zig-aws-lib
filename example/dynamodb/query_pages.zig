const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    var pages = aws.dynamodb.queryPages(client, a, .{
        .TableName = "Example",
        .KeyConditionExpression = "pk = :id",
        .ExpressionAttributeValues = .{ .@":id" = .{ .S = "user-42" } },
        .Limit = 25,
    });
    defer pages.deinit();
    var count: usize = 0;
    while (try pages.next(arena.allocator())) |page| {
        count += page.Items.len;
        // The items are no longer needed. The iterator keeps its own copy of the last key.
        _ = arena.reset(.retain_capacity);
    }
    std.debug.print("Matching items: {d}\n", .{count});
}
