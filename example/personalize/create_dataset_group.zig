const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.personalize.createDatasetGroup(client, a, .{ .name = "zig-demo" });
    std.debug.print("createDatasetGroup result: {s}\n", .{result});
}
