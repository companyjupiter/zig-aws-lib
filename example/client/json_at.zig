const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try client.jsonAt(a, .ListTables, "/", .{ .Limit = 5 }, aws.dynamodb.Tables);
    std.debug.print("Tables: {d}\n", .{result.TableNames.len});
}
