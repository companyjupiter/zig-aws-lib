const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.route53resolver.listResolverRules(client, a, .{});
    std.debug.print("ResolverRules: {d}\n", .{result.ResolverRules.len});
}
