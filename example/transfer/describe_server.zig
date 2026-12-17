const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.transfer.describeServer(client, a, "s-0123456789abcdef0");
    std.debug.print("ServerId: {s}\n", .{result.ServerId});
}
