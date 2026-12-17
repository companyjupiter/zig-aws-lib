const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ecr = aws.ecr;
    const config = try ecr.getRegistryScanningConfiguration(client, a);
    std.debug.print("Registry scan type {s}\n", .{config.scanType});
    for (config.rules) |rule| for (rule.repositoryFilters) |filter| {
        std.debug.print("  {s} {s} {s}\n", .{ filter.filterType, filter.filter, rule.scanFrequency });
    };
    var cursor: ?[]const u8 = null;
    while (true) {
        const repos = try ecr.describeRepositories(client, a, .{ .nextToken = cursor });
        for (repos.repositories) |repo| {
            const name = repo.repositoryName;
            var token: ?[]const u8 = null;
            while (true) {
                const page = try aws.ecr.describeImages(client, a, .{ .repositoryName = name, .nextToken = token });
                for (page.imageDetails) |image| {
                    std.debug.print("{s}@{s}", .{ name, image.imageDigest });
                    if (image.imageTags.len == 0) std.debug.print(" untagged", .{});
                    for (image.imageTags) |tag| std.debug.print(" {s}", .{tag});
                    std.debug.print("\n", .{});
                }
                token = page.nextToken orelse break;
            }
        }
        const next = repos.nextToken orelse break;
        if (std.mem.eql(u8, next, cursor orelse "")) return error.InvalidNextToken;
        cursor = next;
    }
}
