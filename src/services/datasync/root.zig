//! Create, describe, list and delete DataSync S3 locations.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const S3Config = struct { BucketAccessRoleArn: S };
pub const CreateOptions = struct { S3BucketArn: S, S3Config: S3Config, Subdirectory: ?S = null, S3StorageClass: ?S = null };
pub const Location = struct { LocationArn: S, LocationUri: S, S3Config: ?S3Config = null, S3StorageClass: ?S = null, CreationTime: ?f64 = null };
pub const Page = struct { Locations: []const Location, NextToken: ?S = null };
pub const ListOptions = struct {
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: ListOptions) !void {
        if (self.MaxResults) |size| if (size > 100) return error.InvalidLimit;
    }
};
test "DataSync location page accepts up to 100 results" {
    try (ListOptions{}).validate();
    try (ListOptions{ .MaxResults = 100 }).validate();
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxResults = 101 }).validate());
}

pub fn createLocationS3(c: *Client, a: A, input: CreateOptions) !S {
    const r = try c.json(a, .CreateLocationS3, input, struct { LocationArn: S });
    return r.LocationArn;
}

pub fn describeLocationS3(c: *Client, a: A, arn: S) !Location {
    return c.json(a, .DescribeLocationS3, .{ .LocationArn = arn }, Location);
}

pub fn listLocations(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    return c.json(a, .ListLocations, options, Page);
}

pub fn deleteLocation(c: *Client, a: A, arn: S) !void {
    return c.json(a, .DeleteLocation, .{ .LocationArn = arn }, void);
}
