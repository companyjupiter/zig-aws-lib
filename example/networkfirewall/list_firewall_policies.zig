const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.networkfirewall.listFirewallPolicies(client, a, .{});
    std.debug.print("FirewallPolicies: {d}\n", .{result.FirewallPolicies.len});
}
