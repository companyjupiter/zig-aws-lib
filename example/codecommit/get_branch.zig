const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const branch = try aws.codecommit.getBranch(client, a, "zig-source", "main");
    std.debug.print("{s} {s}\n", .{ branch.branchName, branch.commitId });
}
