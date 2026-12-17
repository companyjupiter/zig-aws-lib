const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const b = try aws.s3.Bucket.init(client, a, "examplebucket");
    try b.putBytes(a, "demo/hello.txt", "Hello, Zig!", .{ .once = true, .encryption = .aes256 });
}
