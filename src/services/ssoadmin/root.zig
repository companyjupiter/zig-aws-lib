//! List IAM Identity Center instances and manage permission sets.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Instance = struct { InstanceArn: S, IdentityStoreId: S, Name: ?S = null, Status: ?S = null };
pub const Instances = struct { Instances: []const Instance, NextToken: ?S = null };
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Key = struct { InstanceArn: S, PermissionSetArn: S };
pub const CreateOptions = struct { InstanceArn: S, Name: S, Description: ?S = null, SessionDuration: ?S = null };
pub const PermissionSet = struct { Name: S, PermissionSetArn: S, Description: ?S = null, SessionDuration: ?S = null };
const Response = struct { PermissionSet: PermissionSet };
pub const PermissionOptions = struct { InstanceArn: S, MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Page = struct { PermissionSets: []const S, NextToken: ?S = null };
fn validateName(name: S) !void {
    if (name.len == 0 or name.len > 32) return error.InvalidPermissionSetName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_+=,.@-", ch) == null) return error.InvalidPermissionSetName;
}
test "Identity Center permission set names allow punctuation and at most 32 characters" {
    const name: [33]u8 = @splat('a');
    try validateName(name[0..32]);
    try validateName("demo_1+=,.@-");
    for ([_]S{ "", "bad name", "a/b", &name }) |bad| try std.testing.expectError(error.InvalidPermissionSetName, validateName(bad));
}

pub fn listInstances(c: *Client, a: A, options: ListOptions) !Instances {
    return c.json(a, .ListInstances, options, Instances);
}

pub fn createPermissionSet(c: *Client, a: A, input: CreateOptions) !PermissionSet {
    try validateName(input.Name);
    const r = try c.json(a, .CreatePermissionSet, input, Response);
    return r.PermissionSet;
}

pub fn describePermissionSet(c: *Client, a: A, key: Key) !PermissionSet {
    const r = try c.json(a, .DescribePermissionSet, key, Response);
    return r.PermissionSet;
}

pub fn listPermissionSets(c: *Client, a: A, options: PermissionOptions) !Page {
    return c.json(a, .ListPermissionSets, options, Page);
}

pub fn deletePermissionSet(c: *Client, a: A, key: Key) !void {
    return c.json(a, .DeletePermissionSet, key, void);
}
