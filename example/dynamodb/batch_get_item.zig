const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const db = aws.dynamodb;
    const keys = .{ .{ .pk = .{ .S = "order-42" }, .sk = .{ .N = "1" } }, .{ .pk = .{ .S = "order-42" }, .sk = .{ .N = "2" } } };
    var page = try db.batchGetItem(client, a, .{ .RequestItems = .{ .@"zig-order-demo" = .{ .Keys = keys, .ConsistentRead = true } } });
    var found: usize = 0;
    var delay: i64 = 100;
    while (true) {
        if (page.Responses.map.get("zig-order-demo")) |items| {
            for (items) |item| {
                const sk = item.object.get("sk") orelse return error.MissingSortKey;
                const line = sk.object.get("N") orelse return error.InvalidSortKey;
                std.debug.print("Found order line {s}\n", .{line.string});
                found += 1;
            }
        }
        if (!page.needsRetry()) break;
        if (delay > 400) return error.KeysStillPending;
        try client.http.io.sleep(.fromMilliseconds(delay), .awake);
        delay *= 2;
        page = try db.batchGetItem(client, a, .{ .RequestItems = page.UnprocessedKeys });
    }
    std.debug.print("{d} found, {d} missing\n", .{ found, keys.len - found });
}
