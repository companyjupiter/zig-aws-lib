//! Create, inspect and delete WorkSpaces IP access control groups and replace rules.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Rule = struct { ipRule: S, ruleDesc: ?S = null };
pub const CreateOptions = struct { GroupName: S, GroupDesc: ?S = null, UserRules: ?[]const Rule = null };
pub const Group = struct { groupId: S, groupName: S, groupDesc: ?S = null, userRules: []const Rule = &.{} };
pub const Page = struct { Result: []const Group, NextToken: ?S = null };
pub const DescribeOptions = struct {
    GroupIds: ?[]const S = null,
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: DescribeOptions) !void {
        if (self.MaxResults) |size| if (size == 0 or size > 25) return error.InvalidLimit;
    }
};
test "WorkSpaces page accepts 1 to 25 IP groups" {
    try (DescribeOptions{ .MaxResults = 1 }).validate();
    try (DescribeOptions{ .MaxResults = 25 }).validate();
    try std.testing.expectError(error.InvalidLimit, (DescribeOptions{ .MaxResults = 0 }).validate());
    try std.testing.expectError(error.InvalidLimit, (DescribeOptions{ .MaxResults = 26 }).validate());
}

pub fn createIpGroup(c: *Client, a: A, input: CreateOptions) !S {
    const r = try c.json(a, .CreateIpGroup, input, struct { GroupId: S });
    return r.GroupId;
}

pub fn describeIpGroups(c: *Client, a: A, options: DescribeOptions) !Page {
    try options.validate();
    return c.json(a, .DescribeIpGroups, options, Page);
}

pub fn updateRulesOfIpGroup(c: *Client, a: A, id: S, rules: []const Rule) !void {
    return c.json(a, .UpdateRulesOfIpGroup, .{ .GroupId = id, .UserRules = rules }, void);
}

pub fn deleteIpGroup(c: *Client, a: A, id: S) !void {
    return c.json(a, .DeleteIpGroup, .{ .GroupId = id }, void);
}
