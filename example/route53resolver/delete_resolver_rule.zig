const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.route53resolver.deleteResolverRule(client, a, "rslvr-rr-example");
    std.debug.print("Id: {s}\n", .{result.Id});
}
