const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const zone = try aws.route53.getHostedZone(client, a, "ZEXAMPLE123");
    std.debug.print("{s} {s}\n", .{ zone.id, zone.name });
    if (zone.count) |count| std.debug.print("{d} record sets\n", .{count});
}
