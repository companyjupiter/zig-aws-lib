const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try client.request(a, .GetObject, .{ .host = "examplebucket.s3.us-east-1.amazonaws.com", .path = "/hello.txt" });
    std.debug.print("HTTP status: {d}\n", .{result.status});
}
