const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codepipeline.listPipelines(client, a, .{});
    std.debug.print("pipelines: {d}\n", .{result.pipelines.len});
}
