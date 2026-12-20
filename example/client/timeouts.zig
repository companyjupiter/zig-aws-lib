const std = @import("std");
const aws = @import("aws");

pub const local = true;

pub fn run(client: *aws.Client, _: std.mem.Allocator) !void {
    client.timeout_policy = .{ .attempt_ms = 2_000, .total_ms = 5_000 };
    std.debug.print("Attempt limit: {d} ms; total limit: {d} ms\n", .{ client.timeout_policy.attempt_ms.?, client.timeout_policy.total_ms.? });
}
