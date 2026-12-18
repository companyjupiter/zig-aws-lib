const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const glue = aws.glue;
    const db = "zig_catalog";
    var token: ?[]const u8 = null;
    while (true) {
        const tables = try glue.getTables(client, a, db, .{ .NextToken = token });
        for (tables.TableList) |table| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try glue.getTableVersions(client, a, db, table.Name, .{ .NextToken = cursor });
                for (page.TableVersions) |revision| {
                    const count = if (revision.Table.StorageDescriptor) |descriptor| descriptor.Columns.len else 0;
                    std.debug.print("{s} v{s}: {d} columns, {d} partition keys\n", .{ table.Name, revision.VersionId, count, revision.Table.PartitionKeys.len });
                }
                cursor = page.NextToken orelse break;
            }
        }
        token = tables.NextToken orelse break;
    }
}
