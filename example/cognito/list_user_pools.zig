const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cognito.listUserPools(client, a, .{});
    std.debug.print("UserPools: {d}\n", .{result.UserPools.len});
}
