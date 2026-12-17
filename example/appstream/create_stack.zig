const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.appstream.createStack(client, a, .{ .Name = "zig-demo", .DisplayName = "Demo" });
}
