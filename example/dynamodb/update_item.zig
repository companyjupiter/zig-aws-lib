const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = "Example";
    const key = .{ .pk = .{ .S = "user-42" } };
    _ = try aws.dynamodb.updateItem(client, a, .{ .TableName = table, .Key = key, .UpdateExpression = "SET visits = :n", .ExpressionAttributeValues = .{ .@":n" = .{ .N = "1" } } });
}
