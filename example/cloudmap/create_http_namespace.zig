const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cloudmap.createHttpNamespace(client, a, .{ .Name = "zig-demo" });
    std.debug.print("createHttpNamespace result: {s}\n", .{result});
}
