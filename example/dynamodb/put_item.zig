const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = "Example";
    const key = .{ .pk = .{ .S = "user-42" } };
    _ = try aws.dynamodb.putItem(client, a, .{ .TableName = table, .Item = key, .ConditionExpression = "attribute_not_exists(pk)" });
}
