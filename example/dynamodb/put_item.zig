const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = "Example";
    const key = .{ .pk = .{ .S = "user-42" } };
    const result = try aws.dynamodb.putItem(client, a, .{ .TableName = table, .ReturnValues = "ALL_OLD", .Item = key, .ConditionExpression = "attribute_not_exists(pk)" });
    std.debug.print("Previous attributes returned: {any}\n", .{result.Attributes != null});
}
