const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.createQueue(client, a, "zig-orders.fifo");
    const flags = try aws.sqs.getQueueAttributes(client, a, url, &.{"FifoQueue"});
    std.debug.print("{s} FIFO {s}\n", .{ url, flags.map.get("FifoQueue") orelse return error.MissingFifoFlag });
}
