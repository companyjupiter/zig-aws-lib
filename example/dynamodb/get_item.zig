const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = "Example";
    const key = .{ .pk = .{ .S = "user-42" } };
    const result = try aws.dynamodb.getItem(client, a, .{ .TableName = table, .Key = key });
    if (result.Item) |item| {
        std.debug.print("Attribute count: {d}\n", .{item.object.count()});
    } else std.debug.print("No matching item\n", .{});
}
