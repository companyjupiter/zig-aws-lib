const std = @import("std");
const aws = @import("aws");

pub const local = true;

pub fn run(client: *aws.Client, _: std.mem.Allocator) !void {
    client.retry_policy.max_attempts = 3;
    client.retry_policy.base_delay_ms = 100;
    client.retry_policy.max_delay_ms = 1000;
    client.retry_policy.max_elapsed_ms = 5000;
    std.debug.print("Retry policy configured for at most {d} attempts\n", .{client.retry_policy.max_attempts});
}
