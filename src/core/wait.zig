//! Repeats a check until a resource reaches a state, with growing random delays.
const std = @import("std");
const Client = @import("client.zig").Client;
const A = std.mem.Allocator;

pub const Status = enum { waiting, ready, failed };

/// The first delay is `min_delay_ms`. The upper bound of later ones doubles up to `max_delay_ms`,
/// and each is random between the two.
pub const Options = struct {
    min_delay_ms: u64 = 2_000,
    max_delay_ms: u64 = 30_000,
    /// Limits the whole wait, including a request in progress. A check that sends several requests
    /// can pass it, because each of them may take all the time that was left when the check began.
    max_wait_ms: u64 = 300_000,
};

/// Calls `check(context, client, arena)` until it returns `.ready`. It must return an error union
/// with `Status` and use the client it gets.
/// The arena is freed after every check. `.failed` returns `error.WaitFailed`, and the limit
/// `error.WaitTimeout`, up to `min_delay_ms` early when no further check fits. Errors from `check`
/// and cancellation end the wait at once. The clock, sleep and random hooks of `client.retry_policy` apply.
pub fn until(c: *Client, options: Options, context: anytype, comptime check: anytype) !void {
    if (options.min_delay_ms == 0 or options.max_delay_ms < options.min_delay_ms or options.max_wait_ms == 0) return error.InvalidWaitOptions;
    const io = c.http.io;
    const clock = c.retry_policy;
    const total = c.timeout_policy.total_ms;
    defer c.timeout_policy.total_ms = total;
    var arena = std.heap.ArenaAllocator.init(c.http.allocator);
    defer arena.deinit();
    const started = clock.now(io);
    var ceiling = options.min_delay_ms;
    while (true) {
        const left = remaining(options, started, clock.now(io));
        if (left == 0) return error.WaitTimeout;
        c.timeout_policy.total_ms = @min(left, total orelse left);
        const status: Status = check(context, c, arena.allocator()) catch |err| {
            if (err == error.AwsDeadlineExceeded and left <= total orelse left) return error.WaitTimeout;
            return err;
        };
        _ = arena.reset(.free_all);
        switch (status) {
            .waiting => {},
            .ready => return,
            .failed => return error.WaitFailed,
        }
        const rest = remaining(options, started, clock.now(io));
        if (rest <= options.min_delay_ms) return error.WaitTimeout;
        const delay = options.min_delay_ms + clock.randomValue(io) % (ceiling - options.min_delay_ms + 1);
        // Leaves time for one last check.
        try clock.sleep(io, @min(delay, rest - options.min_delay_ms));
        ceiling = @min(options.max_delay_ms, ceiling *| 2);
    }
}

fn remaining(options: Options, started: i64, now: i64) u64 {
    return options.max_wait_ms -| @as(u64, @intCast(@max(0, now -| started)));
}

/// A clock that moves only when the wait sleeps, and a resource whose states are listed.
const Script = struct {
    states: []const Status = &.{.waiting},
    time: i64 = 0,
    random: u64 = 0,
    delays: [16]u64 = undefined,
    sleeps: usize = 0,
    checks: usize = 0,
    /// Fails the check with this index.
    broken_check: ?struct { usize, anyerror } = null,
    /// Cancels this sleep, counted from 1.
    canceled_sleep: ?usize = null,
    check_ms: i64 = 0,
    limit: ?u64 = null,

    fn from(context: ?*anyopaque) *Script {
        return @ptrCast(@alignCast(context.?));
    }
    fn now(context: ?*anyopaque, _: std.Io) i64 {
        return from(context).time;
    }
    fn sleep(context: ?*anyopaque, _: std.Io, ms: u64) anyerror!void {
        const s = from(context);
        if (s.sleeps < s.delays.len) s.delays[s.sleeps] = ms;
        s.sleeps += 1;
        s.time += @intCast(ms);
        if (s.canceled_sleep == s.sleeps) return error.Canceled;
    }
    fn sample(context: ?*anyopaque, _: std.Io) u64 {
        return from(context).random;
    }
    fn check(s: *Script, c: *Client, a: A) !Status {
        _ = try a.alloc(u8, 4096);
        const i = s.checks;
        s.checks += 1;
        s.time += s.check_ms;
        s.limit = c.timeout_policy.total_ms;
        if (s.broken_check) |broken| if (broken[0] == i) return broken[1];
        return s.states[@min(i, s.states.len - 1)];
    }
    fn run(s: *Script, options: Options, total_ms: ?u64) !void {
        var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
        defer client.deinit();
        client.retry_policy = .{ .context = s, .now_ms = now, .sleep_ms = sleep, .random = sample };
        client.timeout_policy.total_ms = total_ms;
        defer std.debug.assert(std.meta.eql(client.timeout_policy.total_ms, total_ms));
        return until(&client, options, s, check);
    }
};

test "Waiting ends when the state is reached" {
    var ready: Script = .{ .states = &.{.ready} };
    try ready.run(.{}, null);
    try std.testing.expectEqual(0, ready.sleeps);
    var later: Script = .{ .states = &.{ .waiting, .waiting, .ready } };
    try later.run(.{}, null);
    try std.testing.expectEqual(3, later.checks);
    try std.testing.expectEqual(2, later.sleeps);
}

test "Waiting stops at a failed state or an error" {
    var failed: Script = .{ .states = &.{ .waiting, .failed, .ready } };
    try std.testing.expectError(error.WaitFailed, failed.run(.{}, null));
    try std.testing.expectEqual(2, failed.checks);
    var broken: Script = .{ .broken_check = .{ 1, error.Aws } };
    try std.testing.expectError(error.Aws, broken.run(.{}, null));
    try std.testing.expectEqual(2, broken.checks);
}

test "Waiting delays grow within their limits" {
    const options: Options = .{ .min_delay_ms = 100, .max_delay_ms = 500, .max_wait_ms = 100_000 };
    var shortest: Script = .{ .states = &.{ .waiting, .waiting, .waiting, .waiting, .waiting, .ready } };
    try shortest.run(options, null);
    try std.testing.expectEqualSlices(u64, &.{ 100, 100, 100, 100, 100 }, shortest.delays[0..shortest.sleeps]);
    // One less than a multiple of each range's size, so every delay is the longest possible.
    var longest: Script = .{ .states = shortest.states, .random = 101 * 301 * 401 - 1 };
    try longest.run(options, null);
    try std.testing.expectEqualSlices(u64, &.{ 100, 200, 400, 500, 500 }, longest.delays[0..longest.sleeps]);
}

test "Waiting times out after one last check" {
    const options: Options = .{ .min_delay_ms = 100, .max_delay_ms = 100, .max_wait_ms = 250 };
    var stuck: Script = .{};
    try std.testing.expectError(error.WaitTimeout, stuck.run(options, null));
    try std.testing.expectEqualSlices(u64, &.{ 100, 50 }, stuck.delays[0..stuck.sleeps]);
    try std.testing.expectEqual(3, stuck.checks);
    try std.testing.expectEqual(100, stuck.limit);
}

test "Waiting limits each request to the time left" {
    const options: Options = .{ .max_wait_ms = 10_000 };
    var slow: Script = .{ .broken_check = .{ 1, error.AwsDeadlineExceeded }, .check_ms = 3_000 };
    try std.testing.expectError(error.WaitTimeout, slow.run(options, null));
    try std.testing.expectEqual(5_000, slow.limit);
    // The client's own shorter limit is kept, and its error is not a wait timeout.
    var short: Script = .{ .broken_check = .{ 1, error.AwsDeadlineExceeded } };
    try std.testing.expectError(error.AwsDeadlineExceeded, short.run(options, 700));
    try std.testing.expectEqual(700, short.limit);
}

test "Waiting sends nothing after cancellation" {
    var asleep: Script = .{ .canceled_sleep = 2 };
    try std.testing.expectError(error.Canceled, asleep.run(.{}, null));
    try std.testing.expectEqual(2, asleep.checks);
    var checking: Script = .{ .broken_check = .{ 1, error.Canceled } };
    try std.testing.expectError(error.Canceled, checking.run(.{}, null));
    try std.testing.expectEqual(2, checking.checks);
    try std.testing.expectEqual(1, checking.sleeps);
}

test "Waiting rejects limits that cannot work" {
    var s: Script = .{};
    for ([_]Options{ .{ .min_delay_ms = 0 }, .{ .max_wait_ms = 0 }, .{ .max_delay_ms = 1_999 } }) |options|
        try std.testing.expectError(error.InvalidWaitOptions, s.run(options, null));
    try std.testing.expectEqual(0, s.checks);
}
