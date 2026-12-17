const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.identitystore.createGroup(client, a, .{ .IdentityStoreId = "d-1234567890", .DisplayName = "zig-demo" });
    std.debug.print("IdentityStoreId: {s}\n", .{result.IdentityStoreId});
}
