const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.networkfirewall.createFirewallPolicy(client, a, .{ .FirewallPolicyName = "zig-demo", .FirewallPolicy = .{ .StatelessDefaultActions = &.{"aws:forward_to_sfe"}, .StatelessFragmentDefaultActions = &.{"aws:forward_to_sfe"} } });
    std.debug.print("Policy: {s}\n", .{result.FirewallPolicyResponse.FirewallPolicyArn});
}
