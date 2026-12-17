const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const page = try aws.dynamodb.listTables(client, a, .{ .Limit = 10 });
    if (page.LastEvaluatedTableName) |cursor| {
        _ = try aws.dynamodb.listTables(client, a, .{ .Limit = 10, .ExclusiveStartTableName = cursor });
    }
}
