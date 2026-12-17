const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.codeconnections.deleteConnection(client, a, "arn:aws:codeconnections:us-east-1:123456789012:connection/12345678-1234-1234-1234-123456789012");
    std.debug.print("Connection deleted\n", .{});
}
