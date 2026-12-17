const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.datasync.deleteLocation(client, a, "arn:aws:datasync:us-east-1:123456789012:location/loc-00000000000000001");
}
