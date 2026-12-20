const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var key: aws.typed.AttributeMap = .{};
    try key.map.put(a, "pk", .{ .S = "user-42" });
    const request: aws.typed.Request(.dynamo_get) = .{ .TableName = "Example", .Key = key, .ConsistentRead = true, .ReturnConsumedCapacity = .TOTAL };
    const result: aws.typed.Response(.dynamo_get) = try aws.typed.call(client, a, .dynamo_get, request);
    std.debug.print("Item present: {}\n", .{result.Item != null});
}
