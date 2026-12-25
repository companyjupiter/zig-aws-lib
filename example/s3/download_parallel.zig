const std = @import("std");
const aws = @import("aws");

pub const usage = " BUCKET KEY DESTINATION";
pub const arg_count = 3;

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try client.resolve(0);
    return runArgs(client, a, &.{ "examplebucket", "demo/large.bin", "downloaded.bin" });
}

pub fn runArgs(client: *aws.Client, a: std.mem.Allocator, args: []const []const u8) !void {
    if (args.len != arg_count) return error.InvalidArguments;
    const bucket = try aws.s3.Bucket.init(client, a, args[0]);
    const size = try bucket.downloadFile(a, args[1], std.Io.Dir.cwd(), args[2], .{ .parallel = 8 });
    std.debug.print("Downloaded {d} bytes to {s}\n", .{ size, args[2] });
}
