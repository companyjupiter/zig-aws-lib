const std = @import("std");
const aws = @import("aws");

const Source = struct {
    value: aws.Credentials,

    fn resolve(ctx: *anyopaque, _: std.Io, _: i64) anyerror!aws.Credentials {
        const source: *Source = @ptrCast(@alignCast(ctx));
        return source.value;
    }
};

pub fn run(client: *aws.Client, a: std.mem.Allocator, io: std.Io) !void {
    const now = std.Io.Timestamp.now(io, .real).toSeconds();
    const creds: aws.Credentials = .{ .access_key = "EXAMPLE", .secret = "example-only" };
    try creds.validate();
    client.credentials = creds;
    defer client.credentials = null;
    const b = try aws.s3.Bucket.init(client, a, "examplebucket");
    const url = try b.presignDownload(a, "demo/hello.txt", .{ .expires_s = 60 });
    std.debug.print("Download URL length: {d}\n", .{url.len});

    client.credentials = null;
    var source = Source{ .value = creds };
    client.provider = .{ .context = &source, .resolve = Source.resolve };
    defer client.provider = null;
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
    const resolved = try client.resolve(now);
    const date = try aws.sigv4.timestamp(now);
    try @import("iam.zig").run(resolved, &date);
    try @import("sigv4.zig").run(a, resolved, &date);
}
