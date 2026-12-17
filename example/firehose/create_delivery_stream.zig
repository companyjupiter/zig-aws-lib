const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.firehose.createDeliveryStream(client, a, "zig-demo", .{ .BucketARN = "arn:aws:s3:::examplebucket", .RoleARN = "arn:aws:iam::123456789012:role/demo" });
}
