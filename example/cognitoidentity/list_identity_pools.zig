const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cognitoidentity.listIdentityPools(client, a, .{});
    std.debug.print("IdentityPools: {d}\n", .{result.IdentityPools.len});
}
