const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.redshiftserverless.createNamespace(client, a, .{ .namespaceName = "zig-demo" });
    std.debug.print("namespaceName: {s}\n", .{result.namespaceName});
}
