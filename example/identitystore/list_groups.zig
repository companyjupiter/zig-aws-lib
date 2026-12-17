const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.identitystore.listGroups(client, a, .{ .IdentityStoreId = "d-1234567890" });
    std.debug.print("Groups: {d}\n", .{result.Groups.len});
}
