const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const arn = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000";
    try aws.acm.removeTagsFromCertificate(client, a, arn, &.{.{ .Key = "team", .Value = "demo" }});
    std.debug.print("Requested removal of team=demo from {s}\n", .{arn});
}
