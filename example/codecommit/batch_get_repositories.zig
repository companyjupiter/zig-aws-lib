const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cc = aws.codecommit;
    var cursor: ?[]const u8 = null;
    var incomplete = false;
    while (true) {
        const page = try cc.listRepositories(client, a, .{ .nextToken = cursor });
        var remaining = page.repositories;
        while (remaining.len != 0) {
            var names: [25][]const u8 = undefined;
            const n = @min(remaining.len, names.len);
            for (remaining[0..n], 0..) |repo, i| names[i] = repo.repositoryName;
            const batch = try cc.batchGetRepositories(client, a, names[0..n]);
            for (batch.repositories) |repo| std.debug.print("{s}: {s}\n", .{ repo.repositoryName, repo.defaultBranch orelse "(no default branch)" });
            for (batch.repositoriesNotFound) |name| std.debug.print("Missing: {s}\n", .{name});
            for (batch.errors) |item| std.debug.print("{s}: {s}\n", .{ item.repositoryName orelse "unknown", item.errorCode orelse "unknown error" });
            if (batch.repositoriesNotFound.len != 0 or batch.errors.len != 0 or batch.repositories.len != n) incomplete = true;
            remaining = remaining[n..];
        }
        cursor = page.nextToken orelse break;
    }
    if (incomplete) return error.IncompleteInventory;
}
