//! Create, describe, list and delete Network Firewall policies.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Key = struct {
    FirewallPolicyName: ?S = null,
    FirewallPolicyArn: ?S = null,
    fn validate(self: Key) !void {
        if ((self.FirewallPolicyName == null) == (self.FirewallPolicyArn == null)) return error.InvalidPolicySelector;
    }
};
pub const Policy = struct { StatelessDefaultActions: []const S, StatelessFragmentDefaultActions: []const S, StatefulRuleGroupReferences: ?[]const struct { ResourceArn: S, Priority: ?u32 = null } = null };
pub const CreateOptions = struct { FirewallPolicyName: S, FirewallPolicy: Policy, Description: ?S = null };
pub const Metadata = struct { FirewallPolicyName: S, FirewallPolicyId: S, FirewallPolicyArn: S, FirewallPolicyStatus: ?S = null, Description: ?S = null };
pub const Response = struct { FirewallPolicyResponse: Metadata, UpdateToken: S, FirewallPolicy: ?Policy = null };
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Page = struct { FirewallPolicies: []const struct { Name: S, Arn: S }, NextToken: ?S = null };
test "Network Firewall selector requires a name or ARN exclusively" {
    try (Key{ .FirewallPolicyName = "demo" }).validate();
    try (Key{ .FirewallPolicyArn = "arn" }).validate();
    try std.testing.expectError(error.InvalidPolicySelector, (Key{}).validate());
    try std.testing.expectError(error.InvalidPolicySelector, (Key{ .FirewallPolicyName = "demo", .FirewallPolicyArn = "arn" }).validate());
}

pub fn createFirewallPolicy(c: *Client, a: A, input: CreateOptions) !Response {
    return c.json(a, .CreateFirewallPolicy, input, Response);
}

pub fn describeFirewallPolicy(c: *Client, a: A, key: Key) !Response {
    try key.validate();
    return c.json(a, .DescribeFirewallPolicy, key, Response);
}

pub fn listFirewallPolicies(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListFirewallPolicies, options, Page);
}

pub fn deleteFirewallPolicy(c: *Client, a: A, key: Key) !Metadata {
    try key.validate();
    const r = try c.json(a, .DeleteFirewallPolicy, key, struct { FirewallPolicyResponse: Metadata });
    return r.FirewallPolicyResponse;
}
