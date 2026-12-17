const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.datasync.describeLocationS3(client, a, "arn:aws:datasync:us-east-1:123456789012:location/loc-00000000000000001");
    std.debug.print("LocationArn: {s}\n", .{result.LocationArn});
}
