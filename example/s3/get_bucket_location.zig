const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const bucket = try aws.s3.Bucket.init(client, a, "examplebucket");
    const region = try bucket.getBucketLocation(a);
    std.debug.print("{s}\n", .{region});
}
