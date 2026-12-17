const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.networkfirewall.describeFirewallPolicy(client, a, .{ .FirewallPolicyName = "zig-demo" });
    std.debug.print("Policy: {s}\n", .{result.FirewallPolicyResponse.FirewallPolicyArn});
}
