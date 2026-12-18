const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ca = aws.codeartifact;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try ca.listDomains(client, a, .{ .nextToken = token });
        for (page.domains) |domain| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const repos = try ca.listRepositoriesInDomain(client, a, domain.name, domain.owner, .{ .nextToken = cursor });
                for (repos.repositories) |repo| {
                    const detail = try ca.describeRepository(client, a, domain.name, domain.owner, repo.name);
                    std.debug.print("{s}/{s}: {d} upstreams\n", .{ domain.name, detail.name, detail.upstreams.len });
                    for (detail.upstreams) |source| std.debug.print("  {s}\n", .{source.repositoryName});
                }
                cursor = repos.nextToken orelse break;
            }
        }
        token = page.nextToken orelse break;
    }
}
