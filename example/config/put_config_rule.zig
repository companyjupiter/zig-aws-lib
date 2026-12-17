const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.config.putConfigRule(client, a, .{ .ConfigRuleName = "zig-demo", .Source = .{ .SourceIdentifier = "S3_BUCKET_VERSIONING_ENABLED" } });
}
