//! Create, describe, list and delete standard accelerators.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

/// Reuse the token only for retries of the same creation request.
pub const CreateOptions = struct { Name: S, IdempotencyToken: S, Enabled: bool = false };
pub const Accelerator = struct { AcceleratorArn: S, Name: S, Enabled: bool, Status: S, DnsName: ?S = null };
const Response = struct { Accelerator: Accelerator };
pub const Page = struct { Accelerators: []const Accelerator = &.{}, NextToken: ?S = null };
pub const ListOptions = struct {
    NextToken: ?S = null,
    MaxResults: ?u32 = null,
    fn validate(self: ListOptions) !void {
        if (self.MaxResults) |n| if (n < 1 or n > 100) return error.InvalidPageSize;
    }
};
test "Global Accelerator page size includes 1 and 100" {
    try (ListOptions{}).validate();
    for ([_]u32{ 1, 100 }) |n| try (ListOptions{ .MaxResults = n }).validate();
    for ([_]u32{ 0, 101 }) |n| try std.testing.expectError(error.InvalidPageSize, (ListOptions{ .MaxResults = n }).validate());
}

pub fn createAccelerator(c: *Client, a: A, input: CreateOptions) !Accelerator {
    const r = try c.json(a, .CreateAccelerator, input, Response);
    return r.Accelerator;
}

pub fn describeAccelerator(c: *Client, a: A, arn: S) !Accelerator {
    const r = try c.json(a, .DescribeAccelerator, .{ .AcceleratorArn = arn }, Response);
    return r.Accelerator;
}

pub fn listAccelerators(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    return c.json(a, .ListAccelerators, options, Page);
}

pub fn deleteAccelerator(c: *Client, a: A, arn: S) !void {
    return c.json(a, .DeleteAccelerator, .{ .AcceleratorArn = arn }, void);
}
