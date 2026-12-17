const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cc = aws.codecommit;
    var token: ?[]const u8 = null;
    while (true) {
        const repos = try cc.listRepositories(client, a, .{ .nextToken = token });
        for (repos.repositories) |repo| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try cc.listBranches(client, a, repo.repositoryName, cursor);
                for (page.branches) |name| {
                    const branch = try cc.getBranch(client, a, repo.repositoryName, name);
                    const commit = try cc.getCommit(client, a, repo.repositoryName, branch.commitId);
                    std.debug.print("{s} {s} {s} parents={d}\n", .{ repo.repositoryName, name, commit.commitId, commit.parents.len });
                }
                cursor = page.nextToken orelse break;
            }
        }
        token = repos.nextToken orelse break;
    }
}
