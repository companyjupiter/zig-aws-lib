const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const glue = aws.glue;
    const db = "zig_catalog";
    var token: ?[]const u8 = null;
    while (true) {
        const tables = try glue.getTables(client, a, db, .{ .NextToken = token });
        for (tables.TableList) |table| {
            const latest = try glue.getTableVersion(client, a, db, table.Name, null);
            std.debug.print("{s} v{s}\n", .{ table.Name, latest.VersionId });
            if (latest.Table.StorageDescriptor) |descriptor| {
                for (descriptor.Columns) |column| std.debug.print("  {s}: {s}\n", .{ column.Name, column.Type orelse "unknown" });
            }
        }
        token = tables.NextToken orelse break;
    }
}
