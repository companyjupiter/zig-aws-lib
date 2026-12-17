const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = try aws.dynamodb.describeTable(client, a, "zig-order-demo");
    std.debug.print("{s} {s}\n", .{ table.TableName, table.TableStatus });
    for (table.KeySchema) |key| std.debug.print("{s} {s}\n", .{ key.KeyType, key.AttributeName });
}
