const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codebuild.listProjects(client, a, null);
    for (result.projects) |item| std.debug.print("{s}\n", .{item});
}
