const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const b = try aws.s3.Bucket.init(client, a, "examplebucket");
    for (try b.listObjectsV2(a, "demo/")) |obj| std.debug.print("{s} {d}\n", .{ obj.key, obj.size });
}
