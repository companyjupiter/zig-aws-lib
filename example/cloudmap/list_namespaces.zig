const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cloudmap.listNamespaces(client, a, .{});
    std.debug.print("Namespaces: {d}\n", .{result.Namespaces.len});
}
