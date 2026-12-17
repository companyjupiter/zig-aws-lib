const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const arn = try aws.codeconnections.createConnection(client, a, .{ .ConnectionName = "zig-demo", .ProviderType = "GitHub" });
    const link = try aws.codeconnections.getConnection(client, a, arn);
    std.debug.print("{s} {s}\n", .{ arn, link.ConnectionStatus });
}
