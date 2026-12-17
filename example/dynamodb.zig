const std = @import("std");
const aws = @import("aws");
const Allocator = std.mem.Allocator;

const table = "Example";
const key = .{ .pk = .{ .S = "user-42" } };

pub fn getItem(client: *aws.Client, a: Allocator) !void {
    _ = try aws.dynamodb.getItem(client, a, .{ .TableName = table, .Key = key });
}

pub fn putItem(client: *aws.Client, a: Allocator) !void {
    _ = try aws.dynamodb.putItem(client, a, .{ .TableName = table, .Item = key, .ConditionExpression = "attribute_not_exists(pk)" });
}

pub fn updateItem(client: *aws.Client, a: Allocator) !void {
    _ = try aws.dynamodb.updateItem(client, a, .{ .TableName = table, .Key = key, .UpdateExpression = "SET visits = :n", .ExpressionAttributeValues = .{ .@":n" = .{ .N = "1" } } });
}

pub fn deleteItem(client: *aws.Client, a: Allocator) !void {
    _ = try aws.dynamodb.deleteItem(client, a, .{ .TableName = table, .Key = key });
}

pub fn query(client: *aws.Client, a: Allocator) !void {
    _ = try aws.dynamodb.query(client, a, .{ .TableName = table, .KeyConditionExpression = "pk = :id", .ExpressionAttributeValues = .{ .@":id" = key.pk } });
}

pub fn scan(client: *aws.Client, a: Allocator) !void {
    _ = try aws.dynamodb.scan(client, a, .{ .TableName = table, .Limit = 10 });
}

pub fn listTables(client: *aws.Client, a: Allocator) !void {
    const page = try aws.dynamodb.listTables(client, a, .{ .Limit = 10 });
    if (page.LastEvaluatedTableName) |cursor| {
        _ = try aws.dynamodb.listTables(client, a, .{ .Limit = 10, .ExclusiveStartTableName = cursor });
    }
}
