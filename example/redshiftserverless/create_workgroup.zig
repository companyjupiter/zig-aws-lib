const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.redshiftserverless.createWorkgroup(client, a, .{ .namespaceName = "zig-demo", .workgroupName = "zig-demo" });
    std.debug.print("namespaceName: {s}\n", .{result.namespaceName});
}
