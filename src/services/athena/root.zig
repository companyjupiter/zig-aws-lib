//! Create, get, list and delete Athena workgroups.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const CreateOptions = struct { Name: S, Description: ?S = null };
pub const WorkGroup = struct { Name: S, Description: ?S = null, State: ?S = null, CreationTime: ?f64 = null };
pub const ListOptions = struct {
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: ListOptions) !void {
        const size = self.MaxResults orelse return;
        if (size == 0 or size > 50) return error.InvalidLimit;
    }
};
pub const Page = struct { WorkGroups: []const WorkGroup, NextToken: ?S = null };
test "Athena workgroup page size accepts 1 through 50" {
    try (ListOptions{ .MaxResults = 1 }).validate();
    try (ListOptions{ .MaxResults = 50 }).validate();
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 0 }).validate());
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 51 }).validate());
}

pub fn createWorkGroup(c: *Client, a: A, input: CreateOptions) !void {
    return c.json(a, .CreateWorkGroup, input, void);
}

pub fn getWorkGroup(c: *Client, a: A, name: S) !WorkGroup {
    const r = try c.json(a, .GetWorkGroup, .{ .WorkGroup = name }, struct { WorkGroup: WorkGroup });
    return r.WorkGroup;
}

pub fn listWorkGroups(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    return c.json(a, .ListWorkGroups, options, Page);
}

pub fn deleteWorkGroup(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteWorkGroup, .{ .WorkGroup = name }, void);
}
