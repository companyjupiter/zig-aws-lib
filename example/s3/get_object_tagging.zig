const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const bucket = try aws.s3.Bucket.init(client, a, "examplebucket");
    const tags = try bucket.getObjectTagging(a, "demo/report.txt");
    std.debug.print("Object tags: {d}\n", .{tags.len});
}
