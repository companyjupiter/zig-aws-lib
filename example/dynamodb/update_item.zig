const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = "Example";
    const key = .{ .pk = .{ .S = "user-42" } };
    const result = try aws.dynamodb.updateItem(client, a, .{ .TableName = table, .ReturnValues = "ALL_OLD", .Key = key, .UpdateExpression = "SET visits = :n", .ExpressionAttributeValues = .{ .@":n" = .{ .N = "1" } } });
    std.debug.print("Previous attributes returned: {any}\n", .{result.Attributes != null});
}
