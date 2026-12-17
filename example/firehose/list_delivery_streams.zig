const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.firehose.listDeliveryStreams(client, a, .{});
    for (result.DeliveryStreamNames) |item| std.debug.print("{s}\n", .{item});
}
