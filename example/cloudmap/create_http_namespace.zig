const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.cloudmap.createHttpNamespace(client, a, .{ .Name = "zig-demo" });
}
