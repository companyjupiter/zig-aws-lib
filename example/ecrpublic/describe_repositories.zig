const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ecr = aws.ecrpublic;
    var cursor: ?[]const u8 = null;
    while (true) {
        const page = try ecr.describeRepositories(client, a, .{ .maxResults = 20, .nextToken = cursor });
        for (page.repositories) |repo| {
            std.debug.print("{s}\n", .{repo.repositoryUri});
            var token: ?[]const u8 = null;
            while (true) {
                const images = try ecr.describeImages(client, a, .{ .registryId = repo.registryId, .repositoryName = repo.repositoryName, .maxResults = 50, .nextToken = token });
                for (images.imageDetails) |image| std.debug.print("  {s} ({d} tags)\n", .{ image.imageDigest, image.imageTags.len });
                token = images.nextToken orelse break;
            }
        }
        cursor = page.nextToken orelse break;
    }
}
