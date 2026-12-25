const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const db = aws.dynamodb;
    const table = try db.createTable(client, a, .{ .name = "zig-order-demo", .partition_key = .{ .name = "pk" }, .sort_key = .{ .name = "sk", .kind = .N } });
    std.debug.print("Created {s}\n", .{table.TableName});
    try db.waitForTable(client, table.TableName, .active, .{ .min_delay_ms = 1_000, .max_wait_ms = 60_000 });
    const key = .{ .pk = .{ .S = "order-42" }, .sk = .{ .N = "1" } };
    const write = try db.putItem(client, a, .{ .TableName = table.TableName, .Item = .{ .pk = key.pk, .sk = key.sk, .state = .{ .S = "pending" } }, .ConditionExpression = "attribute_not_exists(pk)" });
    if (write.Attributes != null) return error.UnexpectedPreviousItem;
    const read = try db.getItem(client, a, .{ .TableName = table.TableName, .Key = key, .ConsistentRead = true });
    const item = read.Item orelse return error.OrderNotFound;
    const state = item.object.get("state") orelse return error.MissingState;
    const value = state.object.get("S") orelse return error.MissingState;
    if (!std.mem.eql(u8, value.string, "pending")) return error.WrongState;
    std.debug.print("Order status {s}\n", .{value.string});
}
