const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const io = client.http.io;
    const file = try std.Io.Dir.cwd().openFile(io, "build.zig", .{});
    defer file.close(io);
    var hash = std.crypto.hash.sha2.Sha256.init(.{});
    var offset: u64 = 0;
    var buf: [16384]u8 = undefined;
    while (true) {
        const n = try file.readPositionalAll(io, &buf, offset);
        hash.update(buf[0..n]);
        offset += n;
        if (n < buf.len) break;
    }
    const digest = std.fmt.bytesToHex(hash.finalResult(), .lower);
    const b = try aws.s3.Bucket.init(client, a, "examplebucket");
    try b.putObject(a, "demo/build.zig", file, &digest, .{ .once = true });
}
