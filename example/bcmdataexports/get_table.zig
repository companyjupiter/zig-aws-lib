const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const table = try aws.bcmdataexports.getTable(client, a, .{ .TableName = "COST_AND_USAGE_REPORT" });
    for (table.Schema orelse &.{}) |column| std.debug.print("{s}: {s}\n", .{ column.Name orelse "(unnamed)", column.Type orelse "(unknown)" });
}
