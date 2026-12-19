const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const page = try aws.bcmdataexports.listTables(client, a, .{ .MaxResults = 100 });
    for (page.Tables orelse &.{}) |table| std.debug.print("{s}\n", .{table.TableName orelse "(unnamed)"});
}
