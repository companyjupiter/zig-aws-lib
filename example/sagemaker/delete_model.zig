const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.sagemaker.deleteModel(client, a, "zig-demo");
}
