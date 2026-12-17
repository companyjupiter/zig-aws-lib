const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ttl = try aws.dynamodb.describeTimeToLive(client, a, "Example");
    std.debug.print("TTL {s}, attribute {s}\n", .{ ttl.TimeToLiveStatus, ttl.AttributeName orelse "unset" });
}
