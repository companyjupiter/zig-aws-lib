const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.redshiftdata.executeStatement(client, a, .{ .WorkgroupName = "zig-demo", .Database = "dev", .Sql = "SELECT 1 AS n" });
}
