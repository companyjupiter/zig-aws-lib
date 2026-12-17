//! Create FSx for Lustre SCRATCH_2 file systems, describe and delete file systems.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

/// StorageCapacity is in GiB. Scratch storage is temporary.
pub const LustreOptions = struct { SubnetId: S, StorageCapacity: u32, ClientRequestToken: ?S = null };
pub const FileSystem = struct { FileSystemId: S, FileSystemType: S, Lifecycle: S, StorageCapacity: ?u32 = null, DNSName: ?S = null, SubnetIds: []const S = &.{} };
pub const Deletion = struct { FileSystemId: S, Lifecycle: S };
pub const Page = struct { FileSystems: []const FileSystem, NextToken: ?S = null };
pub const DescribeOptions = struct {
    FileSystemIds: ?[]const S = null,
    NextToken: ?S = null,
    MaxResults: ?u32 = null,
    fn validate(self: DescribeOptions) !void {
        if (self.FileSystemIds) |ids| if (ids.len > 50) return error.TooManyFileSystems;
    }
};
pub const DeleteOptions = struct { FileSystemId: S, ClientRequestToken: ?S = null };
fn requestToken(io: std.Io, provided: ?S, buffer: *[32]u8) S {
    if (provided) |token| return token;
    var random: [16]u8 = undefined;
    io.random(&random);
    buffer.* = std.fmt.bytesToHex(random, .lower);
    return buffer;
}
test "FSx request token preserves explicit retries and generates fresh defaults" {
    var first: [32]u8 = undefined;
    var second: [32]u8 = undefined;
    try std.testing.expectEqualStrings("retry-1", requestToken(std.testing.io, "retry-1", &first));
    const one = requestToken(std.testing.io, null, &first);
    const two = requestToken(std.testing.io, null, &second);
    try std.testing.expectEqual(@as(usize, 32), one.len);
    try std.testing.expect(!std.mem.eql(u8, one, two));
}
test "FSx ID filter allows at most 50 file systems" {
    const ids: [51]S = @splat("fs-01234567");
    try (DescribeOptions{}).validate();
    try (DescribeOptions{ .FileSystemIds = ids[0..50] }).validate();
    try std.testing.expectError(error.TooManyFileSystems, (DescribeOptions{ .FileSystemIds = &ids }).validate());
}

pub fn createFileSystem(c: *Client, a: A, input: LustreOptions) !FileSystem {
    var buffer: [32]u8 = undefined;
    const r = try c.json(a, .CreateFileSystem, .{ .FileSystemType = "LUSTRE", .SubnetIds = &[_]S{input.SubnetId}, .StorageCapacity = input.StorageCapacity, .LustreConfiguration = .{ .DeploymentType = "SCRATCH_2" }, .ClientRequestToken = requestToken(c.http.io, input.ClientRequestToken, &buffer) }, struct { FileSystem: FileSystem });
    return r.FileSystem;
}

pub fn describeFileSystems(c: *Client, a: A, options: DescribeOptions) !Page {
    try options.validate();
    return c.json(a, .DescribeFileSystems, options, Page);
}

pub fn deleteFileSystem(c: *Client, a: A, input: DeleteOptions) !Deletion {
    var buffer: [32]u8 = undefined;
    return c.json(a, .DeleteFileSystem, .{ .FileSystemId = input.FileSystemId, .ClientRequestToken = requestToken(c.http.io, input.ClientRequestToken, &buffer) }, Deletion);
}
