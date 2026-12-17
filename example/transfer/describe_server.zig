const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.transfer.describeServer(client, a, "s-0123456789abcdef0");
}
