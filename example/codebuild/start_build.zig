const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Runs the configured build and may incur charges.
    const build = try aws.codebuild.startBuild(client, a, "zig-demo");
    std.debug.print("Started {s} ({s})\n", .{ build.id, build.buildStatus });
}
