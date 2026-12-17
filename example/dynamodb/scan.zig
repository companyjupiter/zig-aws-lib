const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = "Example";
    _ = try aws.dynamodb.scan(client, a, .{ .TableName = table, .Limit = 10 });
}
