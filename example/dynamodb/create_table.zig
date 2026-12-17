const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const db = aws.dynamodb;
    const table = try db.createTable(client, a, .{ .name = "zig-order-demo", .partition_key = .{ .name = "pk" }, .sort_key = .{ .name = "sk", .kind = .N } });
    std.debug.print("Created {s}\n", .{table.TableName});
    for (0..60) |_| {
        const info = db.describeTable(client, a, table.TableName) catch |err| {
            if (err != error.Aws or !std.mem.eql(u8, client.last_error, "ResourceNotFoundException")) return err;
            try client.http.io.sleep(.fromSeconds(1), .awake);
            continue;
        };
        if (std.mem.eql(u8, info.TableStatus, "ACTIVE")) break;
        try client.http.io.sleep(.fromSeconds(1), .awake);
    } else return error.TableActivationTimeout;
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
