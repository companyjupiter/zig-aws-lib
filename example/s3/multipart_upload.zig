const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const key = "demo/multipart.bin";
    const b = try aws.s3.Bucket.init(client, a, "examplebucket");
    const id = try b.createMultipartUpload(a, key, .{});
    errdefer b.abortMultipartUpload(a, key, id) catch |err| std.debug.print("Parts of {s} remain: {s}\n", .{ id, @errorName(err) });
    const chunk = try a.alloc(u8, 5 * 1024 * 1024);
    @memset(chunk, 'z');
    const parts = [_]aws.s3.Part{
        try b.uploadPart(a, key, id, 1, chunk),
        try b.uploadPart(a, key, id, 2, "Only the last part can be under 5 MiB."),
    };
    _ = try b.completeMultipartUpload(a, key, id, &parts, .{});
}
