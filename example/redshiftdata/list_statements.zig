const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.redshiftdata.listStatements(client, a, .{});
    std.debug.print("Statements: {d}\n", .{result.Statements.len});
}
