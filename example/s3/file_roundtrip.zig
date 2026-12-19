const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try client.resolve(0);
    return runArgs(client, a, &.{ "examplebucket", "build.zig", "build-copy.zig" });
}

pub const usage = " BUCKET INPUT OUTPUT";
pub const arg_count = 3;
pub fn runArgs(client: *aws.Client, a: std.mem.Allocator, args: []const []const u8) !void {
    if (args.len != arg_count) return error.InvalidArguments;
    const io = client.http.io;
    const cwd = std.Io.Dir.cwd();
    const bytes = try cwd.readFileAlloc(io, args[1], a, .limited(8 * 1024 * 1024));
    const bucket = try aws.s3.Bucket.init(client, a, args[0]);
    var nonce: [16]u8 = undefined;
    io.random(&nonce);
    const key = try std.fmt.allocPrint(a, "zig-roundtrip/{s}", .{std.fmt.bytesToHex(nonce, .lower)});
    const output = try cwd.createFile(io, args[2], .{ .exclusive = true });
    errdefer cwd.deleteFile(io, args[2]) catch |err| std.debug.print("Output cleanup failed: {s}\n", .{@errorName(err)});
    defer output.close(io);
    std.debug.print("Temporary key: {s}\n", .{key});
    try bucket.putBytes(a, key, bytes, .{ .once = true });
    const downloaded = bucket.getVerifiedObject(a, key, bytes) catch |err| {
        bucket.deleteObject(a, key) catch |cleanup| std.debug.print("Object cleanup failed: {s}\n", .{@errorName(cleanup)});
        return err;
    };
    try bucket.deleteObject(a, key);
    try output.writeStreamingAll(io, downloaded);
    std.debug.print("Verified {d} bytes\n", .{downloaded.len});
}
