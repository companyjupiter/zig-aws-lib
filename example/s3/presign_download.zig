const std = @import("std");
const aws = @import("aws");

pub const local = true;

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const b = try aws.s3.Bucket.init(client, a, "examplebucket");
    const url = try b.presignDownload(a, "demo/hello.txt", .{ .expires_s = 60 });
    std.debug.print("Download URL length: {d}\n", .{url.len});
}
