const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.emr.deleteSecurityConfiguration(client, a, "zig-demo");
}
