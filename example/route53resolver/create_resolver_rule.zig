const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.route53resolver.createResolverRule(client, a, .{ .CreatorRequestId = "zig-demo-1", .Name = "zig-demo", .DomainName = "zig.example.com" });
    std.debug.print("Id: {s}\n", .{result.Id});
}
