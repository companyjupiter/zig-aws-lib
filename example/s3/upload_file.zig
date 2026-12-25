const std = @import("std");
const aws = @import("aws");

pub const usage = " BUCKET KEY FILE";
pub const arg_count = 3;

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try client.resolve(0);
    return runArgs(client, a, &.{ "examplebucket", "demo/large.bin", "build.zig" });
}

pub fn runArgs(client: *aws.Client, a: std.mem.Allocator, args: []const []const u8) !void {
    if (args.len != arg_count) return error.InvalidArguments;
    const io = client.http.io;
    const file = try std.Io.Dir.cwd().openFile(io, args[2], .{});
    defer file.close(io);
    const bucket = try aws.s3.Bucket.init(client, a, args[0]);
    var leftover: ?[]const u8 = null;
    errdefer if (leftover) |id| std.debug.print("Parts remain in S3. Abort upload {s}\n", .{id});
    const done = try bucket.uploadFile(a, args[1], file, .{ .parallel = 8, .once = true, .leftover_upload_id = &leftover });
    std.debug.print("Uploaded {s}\n", .{done.etag});
}
