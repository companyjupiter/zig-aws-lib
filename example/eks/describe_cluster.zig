const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.eks.describeCluster(client, a, "zig-demo");
    std.debug.print("{s} {s}\n", .{ info.arn, info.status orelse "unknown" });
}
