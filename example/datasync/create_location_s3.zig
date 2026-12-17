const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.datasync.createLocationS3(client, a, .{ .S3BucketArn = "arn:aws:s3:::examplebucket", .S3Config = .{ .BucketAccessRoleArn = "arn:aws:iam::123456789012:role/DataSync" }, .Subdirectory = "/demo" });
    std.debug.print("createLocationS3 result: {s}\n", .{result});
}
