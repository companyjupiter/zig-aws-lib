const std = @import("std");
const aws = @import("aws");

/// Each task takes its own share, so it reads only its own error details.
fn queueUrl(client: *aws.Client, a: std.mem.Allocator, name: []const u8) ![]const u8 {
    var shared = client.share();
    defer shared.deinit();
    return aws.sqs.getQueueUrl(&shared, a, name) catch |err| {
        if (shared.last_aws_error) |detail| std.debug.print("{s}: {s}\n", .{ name, detail.code });
        return err;
    };
}

/// The allocator must be thread-safe. std.heap.ArenaAllocator and init.gpa are.
pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const io = client.http.io;
    // The defers finish every request before the caller deinitializes the client.
    var orders = try io.concurrent(queueUrl, .{ client, a, "orders" });
    defer _ = orders.cancel(io) catch {};
    var emails = try io.concurrent(queueUrl, .{ client, a, "emails" });
    defer _ = emails.cancel(io) catch {};
    std.debug.print("{s}\n{s}\n", .{ try orders.await(io), try emails.await(io) });
}
