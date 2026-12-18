const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const athena = aws.athena;
    const id = try athena.createNamedQuery(client, a, .{ .Name = "zig-preview", .Database = "default", .QueryString = "SELECT 1" });
    errdefer athena.deleteNamedQuery(client, a, id) catch std.debug.print("Cleanup failed for {s}\n", .{id});
    const saved = try athena.getNamedQuery(client, a, id);
    std.debug.print("Saved {s} in {s} as {s}\n", .{ saved.Name, saved.Database, id });
}
