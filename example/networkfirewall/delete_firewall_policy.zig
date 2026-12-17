const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.networkfirewall.deleteFirewallPolicy(client, a, .{ .FirewallPolicyName = "zig-demo" });
    std.debug.print("FirewallPolicyName: {s}\n", .{result.FirewallPolicyName});
}
