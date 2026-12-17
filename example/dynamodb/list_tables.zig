const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var cursor: ?[]const u8 = null;
    while (true) {
        const page = try aws.dynamodb.listTables(client, a, .{ .Limit = 10, .ExclusiveStartTableName = cursor });
        for (page.TableNames) |name| std.debug.print("{s}\n", .{name});
        cursor = page.LastEvaluatedTableName orelse break;
    }
}
