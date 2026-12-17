const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.glue.getDatabases(client, a, .{});
    std.debug.print("DatabaseList: {d}\n", .{result.DatabaseList.len});
}
