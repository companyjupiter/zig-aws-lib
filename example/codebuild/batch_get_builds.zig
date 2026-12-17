const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "zig-demo";
    var next: ?[]const u8 = null;
    while (true) {
        const page = try aws.codebuild.listBuildsForProject(client, a, name, next);
        if (page.ids.len > 0) {
            const result = try aws.codebuild.batchGetBuilds(client, a, page.ids);
            for (result.builds) |build| std.debug.print("{s} {s}\n", .{ build.id, build.buildStatus });
            for (result.buildsNotFound) |id| std.debug.print("Missing build {s}\n", .{id});
        }
        next = page.nextToken orelse break;
    }
}
