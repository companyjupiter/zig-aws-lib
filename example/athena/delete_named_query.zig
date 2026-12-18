const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const athena = aws.athena;
    const id = try athena.createNamedQuery(client, a, .{ .Name = "zig-preview", .Database = "default", .QueryString = "SELECT 1" });
    errdefer athena.deleteNamedQuery(client, a, id) catch std.debug.print("Cleanup failed for {s}\n", .{id});
    try athena.deleteNamedQuery(client, a, id);
    std.debug.print("Removed temporary query {s}\n", .{id});
}
