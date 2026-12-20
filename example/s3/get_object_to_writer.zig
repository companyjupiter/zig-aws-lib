const std = @import("std");
const aws = @import("aws");

/// Replace the discarding sink with a file or another caller-owned writer.
pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const bucket = try aws.s3.Bucket.init(client, a, "examplebucket");
    var buffer: [4096]u8 = undefined;
    var output: std.Io.Writer.Discarding = .init(&buffer);
    try bucket.getObjectToWriter(a, "demo/hello.txt", &output.writer, 64 * 1024 * 1024);
    std.debug.print("Streamed {d} bytes\n", .{output.fullCount()});
}
