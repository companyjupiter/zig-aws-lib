const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codecommit.deleteRepository(client, a, "zig-demo");
    if (result) |id| std.debug.print("Deleted {s}\n", .{id});
}
