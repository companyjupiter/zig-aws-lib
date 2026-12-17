const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.appstream.describeStacks(client, a, .{ .Names = &.{"zig-demo"} });
    std.debug.print("Stacks: {d}\n", .{result.Stacks.len});
}
