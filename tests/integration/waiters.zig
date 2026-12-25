//! Waits against scripted resources. waiters.py checks how many requests each one received.
const std = @import("std");
const aws = @import("aws");

const quick: aws.wait.Options = .{ .min_delay_ms = 5, .max_delay_ms = 20, .max_wait_ms = 20_000 };

fn table(client: *aws.Client, name: []const u8, target: aws.dynamodb.TableTarget, options: aws.wait.Options) anyerror!void {
    return aws.dynamodb.waitForTable(client, name, target, options);
}

fn expect(expected: anyerror, result: anyerror!void) !void {
    if (result) |_| return error.UnexpectedSuccess else |err| if (err != expected) return err;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var client = try aws.Client.init(init.gpa, io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };

    try table(&client, "created", .active, quick);
    try table(&client, "deleted", .deleted, quick);
    try expect(error.WaitFailed, table(&client, "leaving", .active, quick));
    try expect(error.Aws, table(&client, "denied", .active, quick));
    if (!std.mem.eql(u8, client.last_error, "AccessDeniedException")) return error.WrongError;
    std.debug.print("PASS table states\n", .{});

    try aws.ec2.waitForInstances(&client, &.{ "i-new", "i-other" }, .running, quick);
    try expect(error.WaitFailed, aws.ec2.waitForInstances(&client, &.{ "i-lost", "i-other" }, .running, quick));
    try expect(error.Aws, aws.ec2.waitForInstances(&client, &.{ "i-gone", "i-other" }, .terminated, quick));
    std.debug.print("PASS instance states\n", .{});

    const started = std.Io.Timestamp.now(io, .awake);
    try expect(error.WaitTimeout, table(&client, "stuck", .active, .{ .min_delay_ms = 20, .max_delay_ms = 20, .max_wait_ms = 200 }));
    try expect(error.WaitTimeout, table(&client, "slow", .active, .{ .min_delay_ms = 5, .max_delay_ms = 5, .max_wait_ms = 400 }));
    const elapsed = started.durationTo(.now(io, .awake)).toMilliseconds();
    if (elapsed < 500 or elapsed > 5_000) return error.WrongLimit;
    if (client.timeout_policy.total_ms != null) return error.LimitNotRestored;
    std.debug.print("PASS time limit during a request\n", .{});

    // One is canceled in its first delay, the other in its first request.
    inline for (.{ "canceled-asleep", "canceled-request" }) |name| {
        var task = try io.concurrent(table, .{ &client, name, .active, aws.wait.Options{ .min_delay_ms = 60_000, .max_delay_ms = 60_000, .max_wait_ms = 600_000 } });
        try io.sleep(.fromMilliseconds(300), .awake);
        try expect(error.Canceled, task.cancel(io));
    }
    try table(&client, "created", .active, quick);
    std.debug.print("PASS cancellation\n", .{});
}
