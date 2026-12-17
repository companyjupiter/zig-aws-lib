const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.personalize.deleteDatasetGroup(client, a, "arn:aws:personalize:us-east-1:123456789012:dataset-group/zig-demo");
}
