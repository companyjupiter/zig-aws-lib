const std = @import("std");
const aws = @import("aws");

pub const local = true;

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const b = try aws.s3.Bucket.init(client, a, "examplebucket");
    const data = "Hello, Zig!";
    var hash: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(data, &hash, .{});
    const upload = try b.presignUpload(a, "demo/hello.txt", .{
        .expires_s = 60,
        .size = data.len,
        .content_type = "text/plain",
        .sha256 = hash,
        .encryption = .{ .kms = "alias/example" },
    });
    // Send these headers unchanged with the PUT.
    std.debug.print("Signed upload headers: {d}\n", .{upload.headers.len});
}
