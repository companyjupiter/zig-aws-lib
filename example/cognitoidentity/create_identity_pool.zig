const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cognitoidentity.createIdentityPool(client, a, .{ .IdentityPoolName = "zig-demo" });
    std.debug.print("IdentityPoolName: {s}\n", .{result.IdentityPoolName});
}
