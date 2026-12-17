const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.cognito.describeUserPool(client, a, "us-east-1_Example");
}
