const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try client.request(a, .GetObject, .{ .host = "examplebucket.s3.us-east-1.amazonaws.com", .path = "/hello.txt" });
}
