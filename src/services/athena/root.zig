//! Create, get, list and delete Athena workgroups.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const NamedQuery = struct { Name: S, Database: S, NamedQueryId: S, QueryString: S, WorkGroup: ?S = null, Description: ?S = null };
pub const QueryIds = struct { NamedQueryIds: []const S = &.{}, NextToken: ?S = null };
pub const QueryBatch = struct { NamedQueries: []const NamedQuery = &.{}, UnprocessedNamedQueryIds: []const struct { NamedQueryId: S, ErrorCode: ?S = null, ErrorMessage: ?S = null } = &.{} };
fn validateIds(ids: []const S) !void {
    if (ids.len == 0 or ids.len > 50) return error.InvalidQueryCount;
}
fn progress(previous: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, previous orelse "")) return error.InvalidNextToken;
}
pub fn listNamedQueries(c: *Client, a: A, group: S, token: ?S) !QueryIds {
    const page = try c.json(a, .ListNamedQueries, .{ .WorkGroup = group, .NextToken = token, .MaxResults = 50 }, QueryIds);
    try progress(token, page.NextToken);
    return page;
}
pub fn getNamedQuery(c: *Client, a: A, id: S) !NamedQuery {
    return (try c.json(a, .GetNamedQuery, .{ .NamedQueryId = id }, struct { NamedQuery: NamedQuery })).NamedQuery;
}
pub fn batchGetNamedQuery(c: *Client, a: A, ids: []const S) !QueryBatch {
    try validateIds(ids);
    return c.json(a, .BatchGetNamedQuery, .{ .NamedQueryIds = ids }, QueryBatch);
}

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
    const page = try c.json(a, .ListWorkGroups, options, Page);
    try progress(options.NextToken, page.NextToken);
    return page;
}

pub fn deleteWorkGroup(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteWorkGroup, .{ .WorkGroup = name }, void);
}

test "Athena named query batches accept one through fifty IDs" {
    const ids: [51]S = @splat("demo");
    try validateIds(ids[0..50]);
    try std.testing.expectError(error.InvalidQueryCount, validateIds(&ids));
    try std.testing.expectError(error.InvalidQueryCount, validateIds(&.{}));
}
test "Athena list tokens must advance" {
    try progress("a", "b");
    try std.testing.expectError(error.InvalidNextToken, progress("a", "a"));
    try std.testing.expectError(error.InvalidNextToken, progress("a", ""));
}
