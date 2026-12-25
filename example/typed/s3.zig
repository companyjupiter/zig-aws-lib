const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const object: aws.typed.Request(.s3_get) = .{ .bucket = "examplebucket", .key = "demo/typed.txt" };
    try aws.typed.call(client, a, .s3_put, .{ .bucket = object.bucket, .key = object.key, .bytes = "Hello, types!", .options = .{ .once = true } });
    const bytes: aws.typed.Response(.s3_get) = try aws.typed.call(client, a, .s3_get, object);
    std.debug.print("{s}\n", .{bytes});
    try aws.typed.call(client, a, .s3_delete, object);
}
