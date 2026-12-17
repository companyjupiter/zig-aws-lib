const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.identitystore.describeGroup(client, a, .{ .IdentityStoreId = "d-1234567890", .GroupId = "00000000-0000-0000-0000-000000000001" });
}
