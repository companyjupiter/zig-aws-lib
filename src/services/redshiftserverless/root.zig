//! Create, get, list and delete Redshift Serverless namespaces and workgroups.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const CreateNamespace = struct { namespaceName: S, dbName: ?S = null };
pub const CreateWorkgroup = struct { namespaceName: S, workgroupName: S, baseCapacity: ?u32 = null, publiclyAccessible: ?bool = null };
pub const Namespace = struct { namespaceName: S, namespaceArn: S, namespaceId: S, status: S, dbName: ?S = null };
pub const Workgroup = struct { namespaceName: S, workgroupName: S, workgroupArn: S, workgroupId: S, status: S, baseCapacity: ?u32 = null, publiclyAccessible: ?bool = null };
pub const ListOptions = struct { maxResults: ?u32 = null, nextToken: ?S = null };
pub const NamespacePage = struct { namespaces: []const Namespace, nextToken: ?S = null };
pub const WorkgroupPage = struct { workgroups: []const Workgroup, nextToken: ?S = null };
fn validateName(name: S) !void {
    if (name.len < 3 or name.len > 64) return error.InvalidRedshiftName;
    for (name) |ch| if (!std.ascii.isLower(ch) and !std.ascii.isDigit(ch) and ch != '-') return error.InvalidRedshiftName;
}
test "Redshift Serverless names use lowercase letters, digits and hyphens" {
    const name: [65]u8 = @splat('a');
    try validateName(name[0..64]);
    try validateName("a-1");
    for ([_]S{ "ab", "ABC", "a_b", &name }) |bad| try std.testing.expectError(error.InvalidRedshiftName, validateName(bad));
}

pub fn createNamespace(c: *Client, a: A, input: CreateNamespace) !Namespace {
    try validateName(input.namespaceName);
    const r = try c.json(a, .RedshiftCreateNamespace, input, struct { namespace: Namespace });
    return r.namespace;
}

pub fn getNamespace(c: *Client, a: A, name: S) !Namespace {
    try validateName(name);
    const r = try c.json(a, .RedshiftGetNamespace, .{ .namespaceName = name }, struct { namespace: Namespace });
    return r.namespace;
}

pub fn listNamespaces(c: *Client, a: A, options: ListOptions) !NamespacePage {
    return c.json(a, .RedshiftListNamespaces, options, NamespacePage);
}

pub fn deleteNamespace(c: *Client, a: A, name: S) !Namespace {
    try validateName(name);
    const r = try c.json(a, .RedshiftDeleteNamespace, .{ .namespaceName = name }, struct { namespace: Namespace });
    return r.namespace;
}

pub fn createWorkgroup(c: *Client, a: A, input: CreateWorkgroup) !Workgroup {
    try validateName(input.namespaceName);
    try validateName(input.workgroupName);
    const r = try c.json(a, .RedshiftCreateWorkgroup, input, struct { workgroup: Workgroup });
    return r.workgroup;
}

pub fn getWorkgroup(c: *Client, a: A, name: S) !Workgroup {
    try validateName(name);
    const r = try c.json(a, .RedshiftGetWorkgroup, .{ .workgroupName = name }, struct { workgroup: Workgroup });
    return r.workgroup;
}

pub fn listWorkgroups(c: *Client, a: A, options: ListOptions) !WorkgroupPage {
    return c.json(a, .RedshiftListWorkgroups, options, WorkgroupPage);
}

pub fn deleteWorkgroup(c: *Client, a: A, name: S) !Workgroup {
    try validateName(name);
    const r = try c.json(a, .RedshiftDeleteWorkgroup, .{ .workgroupName = name }, struct { workgroup: Workgroup });
    return r.workgroup;
}
