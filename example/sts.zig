const std = @import("std");
const aws = @import("aws");
const Allocator = std.mem.Allocator;

pub fn getCallerIdentity(client: *aws.Client, a: Allocator) !void {
    const identity = try aws.sts.getCallerIdentity(client, a);
    std.debug.print("Account {s}\n", .{identity.account});
}

pub fn assumeRole(client: *aws.Client, a: Allocator) !void {
    _ = try aws.sts.assumeRole(client, a, .{ .arn = "arn:aws:iam::123456789012:role/Reader", .session_name = "example" });
}
