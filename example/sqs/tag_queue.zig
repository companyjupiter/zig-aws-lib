const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.getQueueUrl(client, a, "zig-demo");
    try aws.sqs.tagQueue(client, a, url, &.{.{ .key = "team", .value = "demo" }});
    std.debug.print("Set team=demo on {s}\n", .{url});
}
