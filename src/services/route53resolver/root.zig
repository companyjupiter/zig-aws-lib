//! Create SYSTEM rules and get, list and delete Route 53 Resolver rules.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const SystemRule = struct { CreatorRequestId: S, Name: ?S = null, DomainName: S };
pub const Rule = struct { Id: S, Arn: S, DomainName: ?S = null, Name: ?S = null, Status: S, RuleType: S, ResolverEndpointId: ?S = null };
const Response = struct { ResolverRule: Rule };
pub const Page = struct { ResolverRules: []const Rule, NextToken: ?S = null };
pub const ListOptions = struct {
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: ListOptions) !void {
        if (self.MaxResults) |size| if (size == 0 or size > 100) return error.InvalidLimit;
    }
};
test "Route 53 Resolver page accepts 1 to 100 rules" {
    try (ListOptions{ .MaxResults = 1 }).validate();
    try (ListOptions{ .MaxResults = 100 }).validate();
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 0 }).validate());
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 101 }).validate());
}

pub fn createResolverRule(c: *Client, a: A, input: SystemRule) !Rule {
    const r = try c.json(a, .CreateResolverRule, .{ .CreatorRequestId = input.CreatorRequestId, .Name = input.Name, .DomainName = input.DomainName, .RuleType = "SYSTEM" }, Response);
    return r.ResolverRule;
}

pub fn getResolverRule(c: *Client, a: A, id: S) !Rule {
    const r = try c.json(a, .GetResolverRule, .{ .ResolverRuleId = id }, Response);
    return r.ResolverRule;
}

pub fn listResolverRules(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    return c.json(a, .ListResolverRules, options, Page);
}

pub fn deleteResolverRule(c: *Client, a: A, id: S) !Rule {
    const r = try c.json(a, .DeleteResolverRule, .{ .ResolverRuleId = id }, Response);
    return r.ResolverRule;
}
