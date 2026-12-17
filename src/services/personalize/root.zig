//! Create, describe, list and delete Personalize dataset groups.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const CreateOptions = struct { name: S, domain: ?S = null, roleArn: ?S = null, kmsKeyArn: ?S = null };
pub const DatasetGroup = struct { name: S, datasetGroupArn: S, status: S, domain: ?S = null, failureReason: ?S = null, creationDateTime: ?f64 = null, lastUpdatedDateTime: ?f64 = null };
pub const ListOptions = struct { maxResults: ?u32 = null, nextToken: ?S = null };
pub const Page = struct { datasetGroups: []const DatasetGroup, nextToken: ?S = null };
fn validateName(name: S) !void {
    if (name.len == 0 or name.len > 63 or !std.ascii.isAlphanumeric(name[0])) return error.InvalidDatasetGroupName;
    for (name[1..]) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidDatasetGroupName;
}
test "Personalize group names start with an alphanumeric character" {
    const name: [64]u8 = @splat('a');
    try validateName(name[0..63]);
    try validateName("1_a-b");
    for ([_]S{ "", "_a", "-a", "a.b", &name }) |bad| try std.testing.expectError(error.InvalidDatasetGroupName, validateName(bad));
}

pub fn createDatasetGroup(c: *Client, a: A, input: CreateOptions) !S {
    try validateName(input.name);
    const r = try c.json(a, .CreateDatasetGroup, input, struct { datasetGroupArn: S });
    return r.datasetGroupArn;
}

pub fn describeDatasetGroup(c: *Client, a: A, arn: S) !DatasetGroup {
    const r = try c.json(a, .DescribeDatasetGroup, .{ .datasetGroupArn = arn }, struct { datasetGroup: DatasetGroup });
    return r.datasetGroup;
}

pub fn listDatasetGroups(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListDatasetGroups, options, Page);
}

pub fn deleteDatasetGroup(c: *Client, a: A, arn: S) !void {
    return c.json(a, .DeleteDatasetGroup, .{ .datasetGroupArn = arn }, void);
}
