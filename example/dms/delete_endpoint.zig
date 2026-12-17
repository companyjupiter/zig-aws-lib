const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.dms.deleteEndpoint(client, a, "arn:aws:dms:us-east-1:123456789012:endpoint:EXAMPLE");
    std.debug.print("EndpointIdentifier: {s}\n", .{result.EndpointIdentifier});
}
