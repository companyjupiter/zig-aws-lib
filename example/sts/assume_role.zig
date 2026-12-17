const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.sts.assumeRole(client, a, .{ .arn = "arn:aws:iam::123456789012:role/Reader", .session_name = "example" });
}
