const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const rule = try aws.eventbridge.describeRule(client, a, "zig-demo-jobs", null);
    std.debug.print("{s} {s}\n", .{ rule.Arn, rule.State });
}
