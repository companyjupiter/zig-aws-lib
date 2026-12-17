const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.dms.deleteEndpoint(client, a, "arn:aws:dms:us-east-1:123456789012:endpoint:EXAMPLE");
}
