const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const item = try aws.codeconnections.getConnection(client, a, "arn:aws:codeconnections:us-east-1:123456789012:connection/12345678-1234-1234-1234-123456789012");
    std.debug.print("{s} {s}\n", .{ item.ConnectionName, item.ConnectionStatus });
}
