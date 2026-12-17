const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.route53resolver.createResolverRule(client, a, .{ .CreatorRequestId = "zig-demo-1", .Name = "zig-demo", .DomainName = "zig.example.com" });
}
