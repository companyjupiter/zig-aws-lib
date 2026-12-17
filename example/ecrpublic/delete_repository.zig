const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Only delete your own empty test repository.
    const removed = try aws.ecrpublic.deleteRepository(client, a, "zig-demo");
    std.debug.print("Deleted {s}\n", .{removed.repositoryArn});
}
