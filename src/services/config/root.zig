//! Put, describe and delete AWS Config managed rules.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const ManagedRule = struct { ConfigRuleName: S, Source: struct { Owner: S = "AWS", SourceIdentifier: S }, Description: ?S = null, InputParameters: ?S = null };
pub const Rule = struct { ConfigRuleName: S, ConfigRuleArn: ?S = null, ConfigRuleId: ?S = null, ConfigRuleState: ?S = null, Description: ?S = null, Source: struct { Owner: S, SourceIdentifier: ?S = null } };
pub const Page = struct { ConfigRules: []const Rule, NextToken: ?S = null };
pub const DescribeOptions = struct {
    ConfigRuleNames: ?[]const S = null,
    NextToken: ?S = null,
    fn validate(self: DescribeOptions) !void {
        if (self.ConfigRuleNames) |names| if (names.len > 25) return error.TooManyRuleNames;
    }
};
test "Config rule filter accepts at most 25 names" {
    const names: [26]S = @splat("demo");
    try (DescribeOptions{}).validate();
    try (DescribeOptions{ .ConfigRuleNames = names[0..25] }).validate();
    try std.testing.expectError(error.TooManyRuleNames, (DescribeOptions{ .ConfigRuleNames = &names }).validate());
}

pub fn putConfigRule(c: *Client, a: A, rule: ManagedRule) !void {
    return c.json(a, .PutConfigRule, .{ .ConfigRule = rule }, void);
}

pub fn describeConfigRules(c: *Client, a: A, options: DescribeOptions) !Page {
    try options.validate();
    return c.json(a, .DescribeConfigRules, options, Page);
}

pub fn deleteConfigRule(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteConfigRule, .{ .ConfigRuleName = name }, void);
}
