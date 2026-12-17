//! Create, describe, list and delete IAM Identity Store groups.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Key = struct { IdentityStoreId: S, GroupId: S };
pub const CreateOptions = struct { IdentityStoreId: S, DisplayName: S, Description: ?S = null };
pub const Group = struct { GroupId: S, IdentityStoreId: S, DisplayName: ?S = null, Description: ?S = null };
pub const Page = struct { Groups: []const Group, NextToken: ?S = null };
pub const ListOptions = struct {
    IdentityStoreId: S,
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: ListOptions) !void {
        if (self.MaxResults) |size| if (size == 0 or size > 100) return error.InvalidLimit;
    }
};
test "Identity Store page limits include 1 and 100 groups" {
    var options = ListOptions{ .IdentityStoreId = "d-1234567890" };
    for ([_]u32{ 1, 100 }) |limit| {
        options.MaxResults = limit;
        try options.validate();
    }
    for ([_]u32{ 0, 101 }) |limit| {
        options.MaxResults = limit;
        try std.testing.expectError(error.InvalidLimit, options.validate());
    }
}

pub fn createGroup(c: *Client, a: A, input: CreateOptions) !Key {
    return c.json(a, .CreateGroup, input, Key);
}

pub fn describeGroup(c: *Client, a: A, key: Key) !Group {
    return c.json(a, .DescribeGroup, key, Group);
}

pub fn listGroups(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    return c.json(a, .ListGroups, options, Page);
}

pub fn deleteGroup(c: *Client, a: A, key: Key) !void {
    return c.json(a, .DeleteGroup, key, void);
}
