const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const bucket = try aws.s3.Bucket.init(client, a, "examplebucket");
    const state = try bucket.getBucketVersioning(a);
    std.debug.print("{s}\n", .{@tagName(state.status)});
}
