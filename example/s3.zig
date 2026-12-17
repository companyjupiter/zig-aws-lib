const std = @import("std");
const aws = @import("aws");
const Allocator = std.mem.Allocator;
const Bucket = aws.s3.Bucket;

fn bucket(client: *aws.Client, a: Allocator) !Bucket {
    return Bucket.init(client, a, "examplebucket");
}

pub fn putBytes(client: *aws.Client, a: Allocator) !void {
    const b = try bucket(client, a);
    try b.putBytes(a, "demo/hello.txt", "Hello, Zig!", .{ .once = true, .encryption = .aes256 });
}

pub fn putObject(client: *aws.Client, a: Allocator) !void {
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
    const b = try bucket(client, a);
    try b.putObject(a, "demo/build.zig", file, &digest, .{ .once = true });
}

pub fn getObject(client: *aws.Client, a: Allocator) !void {
    const b = try bucket(client, a);
    const data = try b.getObject(a, "demo/hello.txt");
    std.debug.print("{d} bytes\n", .{data.len});
}

pub fn headObject(client: *aws.Client, a: Allocator) !void {
    const b = try bucket(client, a);
    const meta = try b.headObject(a, "demo/hello.txt");
    std.debug.print("Checksum available: {}\n", .{meta.checksum != null});
}

pub fn listObjectsV2(client: *aws.Client, a: Allocator) !void {
    const b = try bucket(client, a);
    for (try b.listObjectsV2(a, "demo/")) |obj| std.debug.print("{s} {d}\n", .{ obj.key, obj.size });
}

pub fn deleteObject(client: *aws.Client, a: Allocator) !void {
    const b = try bucket(client, a);
    try b.deleteObject(a, "demo/hello.txt");
}
