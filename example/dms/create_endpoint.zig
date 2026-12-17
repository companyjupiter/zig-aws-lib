const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.dms.createEndpoint(client, a, "zig-demo", .{ .BucketName = "examplebucket", .ServiceAccessRoleArn = "arn:aws:iam::123456789012:role/DmsDemo" });
    std.debug.print("EndpointIdentifier: {s}\n", .{result.EndpointIdentifier});
}
