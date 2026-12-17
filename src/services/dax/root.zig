//! Manage DAX parameter groups and read or change cache settings.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Group = struct { ParameterGroupName: S, Description: ?S = null };
const Response = struct { ParameterGroup: Group };
pub const GroupOptions = struct { ParameterGroupNames: ?[]const S = null, MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Groups = struct { ParameterGroups: []const Group, NextToken: ?S = null };
pub const Change = struct { ParameterName: S, ParameterValue: S };
pub const Parameter = struct { ParameterName: S, ParameterValue: ?S = null, Description: ?S = null, DataType: ?S = null, Source: ?S = null, AllowedValues: ?S = null };
pub const ParameterOptions = struct { ParameterGroupName: S, Source: ?S = null, MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Parameters = struct { Parameters: []const Parameter, NextToken: ?S = null };
fn validateChanges(changes: []const Change) !void {
    if (changes.len == 0) return error.EmptyChanges;
    for (changes) |change| if (change.ParameterName.len == 0) return error.EmptyParameterName;
}
test "DAX changes require at least one entry and a name for each" {
    const valid = Change{ .ParameterName = "query-ttl-millis", .ParameterValue = "60000" };
    try validateChanges(&.{valid});
    try std.testing.expectError(error.EmptyChanges, validateChanges(&.{}));
    try std.testing.expectError(error.EmptyParameterName, validateChanges(&.{ valid, .{ .ParameterName = "", .ParameterValue = "1" } }));
}

pub fn createParameterGroup(c: *Client, a: A, input: Group) !Group {
    const r = try c.json(a, .CreateParameterGroup, input, Response);
    return r.ParameterGroup;
}

pub fn describeParameterGroups(c: *Client, a: A, options: GroupOptions) !Groups {
    return c.json(a, .DescribeParameterGroups, options, Groups);
}

pub fn describeParameters(c: *Client, a: A, options: ParameterOptions) !Parameters {
    return c.json(a, .DescribeParameters, options, Parameters);
}

pub fn updateParameterGroup(c: *Client, a: A, name: S, changes: []const Change) !Group {
    try validateChanges(changes);
    const r = try c.json(a, .UpdateParameterGroup, .{ .ParameterGroupName = name, .ParameterNameValues = changes }, Response);
    return r.ParameterGroup;
}

pub fn deleteParameterGroup(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteParameterGroup, .{ .ParameterGroupName = name }, void);
}
