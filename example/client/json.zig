const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try client.json(a, .ListTables, .{ .Limit = 5 }, aws.dynamodb.Tables);
}
