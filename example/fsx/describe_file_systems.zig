const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.fsx.describeFileSystems(client, a, .{ .FileSystemIds = &.{"fs-0123456789abcdef0"} });
    std.debug.print("FileSystems: {d}\n", .{result.FileSystems.len});
}
