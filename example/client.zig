const std = @import("std");
const aws = @import("aws");
const Allocator = std.mem.Allocator;

// Prefer service helpers when available. These are the underlying entry points.
pub fn request(client: *aws.Client, a: Allocator) !void {
    _ = try client.request(a, .GetObject, .{ .host = "examplebucket.s3.us-east-1.amazonaws.com", .path = "/hello.txt" });
}

pub fn json(client: *aws.Client, a: Allocator) !void {
    _ = try client.json(a, .ListTables, .{ .Limit = 5 }, aws.dynamodb.Tables);
}

pub fn jsonAt(client: *aws.Client, a: Allocator) !void {
    _ = try client.jsonAt(a, .ListTables, "/", .{ .Limit = 5 }, aws.dynamodb.Tables);
}
