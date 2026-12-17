const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const b = try aws.s3.Bucket.init(client, a, "examplebucket");
    const meta = try b.headObject(a, "demo/hello.txt");
    std.debug.print("Checksum available: {}\n", .{meta.checksum != null});
}
