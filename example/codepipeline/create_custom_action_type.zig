const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.codepipeline.createCustomActionType(client, a, .{ .category = "Build", .provider = "ZigBuild", .version = "1", .inputArtifactDetails = .{ .minimumCount = 1, .maximumCount = 1 }, .outputArtifactDetails = .{ .minimumCount = 0, .maximumCount = 1 } });
}
