const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.cloudwatchlogs.putLogEvents(client, a, "zig-demo", "jobs", &.{.{ .timestamp = @intCast(std.Io.Timestamp.now(client.http.io, .real).toMilliseconds()), .message = "hello" }});
}
