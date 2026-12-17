//! Offline. Supply short-lived credentials in an application and treat URLs as secrets.
const std = @import("std");
const aws = @import("aws");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    client.credentials = .{ .access_key = "EXAMPLE", .secret = "example-only" };
    const bucket = try aws.s3.Bucket.init(&client, a, "examplebucket");
    const url = try bucket.presignDownload(a, "example.txt", .{ .expires_s = 60 });
    std.debug.print("Generated a {d}-byte URL locally.\n", .{url.len});
}
