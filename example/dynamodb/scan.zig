const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = "Example";
    const result = try aws.dynamodb.scan(client, a, .{ .TableName = table, .Limit = 10 });
    std.debug.print("Matching items: {d}\n", .{result.Count});
}
