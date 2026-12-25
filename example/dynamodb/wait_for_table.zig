const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, _: std.mem.Allocator) !void {
    try aws.dynamodb.waitForTable(client, "Example", .active, .{ .max_wait_ms = 60_000 });
    std.debug.print("Example is active\n", .{});
}
