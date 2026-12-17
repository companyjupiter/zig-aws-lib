const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = try aws.glue.getTable(client, a, "zig_catalog", "orders");
    if (table.StorageDescriptor) |storage| {
        for (storage.Columns) |column| std.debug.print("{s} {s}\n", .{ column.Name, column.Type orelse "unknown" });
    }
    for (table.PartitionKeys) |key| std.debug.print("Partition key {s}\n", .{key.Name});
}
