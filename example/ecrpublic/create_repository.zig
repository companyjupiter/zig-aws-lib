const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const repo = try aws.ecrpublic.createRepository(client, a, "zig-demo");
    std.debug.print("Created {s}\n", .{repo.repositoryUri});
}
