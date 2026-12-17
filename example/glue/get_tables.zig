const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const databases = try aws.glue.getDatabases(client, a, .{ .NextToken = token });
        for (databases.DatabaseList) |database| {
            const db = database.Name;
            var next: ?[]const u8 = null;
            while (true) {
                const tables = try aws.glue.getTables(client, a, db, .{ .NextToken = next });
                for (tables.TableList) |table| {
                    const name = table.Name;
                    if (table.StorageDescriptor) |storage| std.debug.print("{s}.{s}: {d} data columns\n", .{ db, name, storage.Columns.len });
                    if (table.PartitionKeys.len == 0) continue;
                    var cursor: ?[]const u8 = null;
                    var count: usize = 0;
                    while (true) {
                        const page = try aws.glue.getPartitions(client, a, db, name, .{ .NextToken = cursor });
                        count += page.Partitions.len;
                        cursor = page.NextToken orelse break;
                    }
                    std.debug.print("{s}.{s}: {d} partitions\n", .{ db, name, count });
                }
                next = tables.NextToken orelse break;
            }
        }
        token = databases.NextToken orelse break;
    }
}
