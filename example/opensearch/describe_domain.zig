const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const detail = try aws.opensearch.describeDomain(client, a, "zig-demo");
    std.debug.print("{s} {s} processing={?}\n", .{ detail.ARN, detail.EngineVersion orelse "unknown", detail.Processing });
}
