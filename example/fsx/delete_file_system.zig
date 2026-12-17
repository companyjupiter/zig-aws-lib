const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.fsx.deleteFileSystem(client, a, .{ .FileSystemId = "fs-0123456789abcdef0" });
    std.debug.print("FileSystemId: {s}\n", .{result.FileSystemId});
}
