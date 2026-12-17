const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.firehose.describeDeliveryStream(client, a, "zig-demo");
    std.debug.print("DeliveryStreamName: {s}\n", .{result.DeliveryStreamName});
}
