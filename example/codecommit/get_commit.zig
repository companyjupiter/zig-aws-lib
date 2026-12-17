const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "zig-source";
    const branch = try aws.codecommit.getBranch(client, a, name, "main");
    const commit = try aws.codecommit.getCommit(client, a, name, branch.commitId);
    std.debug.print("{s} tree={s} parents={d}\n", .{ commit.commitId, commit.treeId, commit.parents.len });
}
