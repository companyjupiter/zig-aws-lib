const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.acm.requestCertificate(client, a, .{ .DomainName = "zig.example.com" });
    std.debug.print("requestCertificate result: {s}\n", .{result});
}
