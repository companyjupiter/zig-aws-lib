const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.sns.publish(client, a, "arn:aws:sns:us-east-1:123456789012:zig-demo", "Hello, Zig!");
}
