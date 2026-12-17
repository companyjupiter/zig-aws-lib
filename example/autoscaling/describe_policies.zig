const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "zig-demo";
    var policy_token: ?[]const u8 = null;
    while (true) {
        const policies = try aws.autoscaling.describePolicies(client, a, name, policy_token);
        for (policies.items) |policy| std.debug.print("  {s} {s}\n", .{ policy.name, policy.kind orelse "unknown" });
        policy_token = policies.next_token orelse break;
    }
}
