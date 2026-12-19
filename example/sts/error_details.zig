const std = @import("std");
const aws = @import("aws");

/// Report structured AWS failure details while the client owns them.
pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = aws.sts.getCallerIdentity(client, a) catch |err| {
        if (err == error.Aws) {
            if (client.last_aws_error) |detail| {
                std.debug.print("AWS HTTP {d}: {s}, attempts {d}, retryable {}\n", .{ detail.status, detail.code, detail.attempts, detail.retryable });
                if (detail.request_id) |id| std.debug.print("Request ID: {s}\n", .{id});
            }
        }
        return err;
    };
}
