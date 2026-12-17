const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cognitoidentity.describeIdentityPool(client, a, "us-east-1:00000000-0000-0000-0000-000000000001");
    std.debug.print("IdentityPoolName: {s}\n", .{result.IdentityPoolName});
}
