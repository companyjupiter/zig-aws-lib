const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.firehose.untagDeliveryStream(client, a, "zig-demo", &.{"owner"});
    std.debug.print("Removed owner from zig-demo\n", .{});
}
