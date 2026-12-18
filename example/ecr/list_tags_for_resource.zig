const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.ecr.describeRepositories(client, a, .{ .nextToken = token });
        for (page.repositories) |repo| {
            const arn = repo.repositoryArn;
            const tags = try aws.ecr.listTagsForResource(client, a, arn);
            for (tags) |tag| {
                if (std.mem.eql(u8, tag.Key, "owner") and tag.Value.len != 0) break;
            } else std.debug.print("Missing owner: {s}\n", .{arn});
        }
        const next = page.nextToken orelse break;
        if (next.len == 0 or std.mem.eql(u8, next, token orelse "")) return error.InvalidNextToken;
        token = next;
    }
}
