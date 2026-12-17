const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.appstream.createStack(client, a, .{ .Name = "zig-demo", .DisplayName = "Demo" });
    std.debug.print("Name: {s}\n", .{result.Name});
}
