const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.glue.getDatabase(client, a, "zig_demo");
    std.debug.print("Name: {s}\n", .{result.Name});
}
