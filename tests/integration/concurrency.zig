//! Parallel requests through shares of one client, against a local HTTP fixture.
const std = @import("std");
const aws = @import("aws");
const config = @import("transport");
const Io = std.Io;

const limit = 4;
const tasks = 16;

/// Hands out a new key per lookup. The fixture rejects the first one.
const Source = struct {
    calls: usize = 0,
    fn resolve(ctx: *anyopaque, io: Io, _: i64) anyerror!aws.Credentials {
        const self: *Source = @ptrCast(@alignCast(ctx));
        self.calls += 1;
        try io.sleep(.fromMilliseconds(5), .awake);
        return .{ .access_key = if (self.calls == 1) "FIRST" else "SECOND", .secret = "fixture" };
    }
};

/// Counts lookups without a lock, because the client promises to make them one at a
/// time. ThreadSanitizer reports this counter if it does not.
const Counted = struct {
    inner: aws.Provider,
    lookups: usize = 0,
    fn provider(self: *Counted) aws.Provider {
        return .{ .context = self, .resolve = resolve, .invalidate = invalidate };
    }
    fn resolve(ctx: *anyopaque, io: Io, now: i64) anyerror!aws.Credentials {
        const self: *Counted = @ptrCast(@alignCast(ctx));
        self.lookups += 1;
        return self.inner.resolve(self.inner.context, io, now);
    }
    fn invalidate(ctx: *anyopaque) void {
        const self: *Counted = @ptrCast(@alignCast(ctx));
        self.inner.invalidate.?(self.inner.context);
    }
};

/// Alternates accepted, rejected and retried requests. Each reply names its request.
fn mixed(parent: *aws.Client, gpa: std.mem.Allocator, task: usize) anyerror!void {
    var client = parent.share();
    defer client.deinit();
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    for (0..12) |step| {
        _ = arena.reset(.retain_capacity);
        const a = arena.allocator();
        const kind = switch ((task + step) % 3) {
            0 => "ok",
            1 => "reject",
            else => "busy",
        };
        const name = try std.fmt.allocPrint(a, "{s}-{d}-{d}", .{ kind, task, step });
        if (aws.sqs.getQueueUrl(&client, a, name)) |url| {
            if (kind[0] != 'o') return error.UnexpectedSuccess;
            if (!std.mem.eql(u8, url, name)) return error.MixedResponse;
            if (client.last_aws_error != null or client.last_error.len != 0) return error.LeakedError;
        } else |err| {
            if (err != error.Aws or kind[0] == 'o') return err;
            const detail = client.last_aws_error orelse return error.MissingErrorDetails;
            if (!std.mem.eql(u8, detail.request_id orelse return error.MissingRequestId, name)) return error.LeakedError;
            if (!std.mem.eql(u8, detail.code, name)) return error.LeakedError;
            if (detail.attempts != @as(usize, if (kind[0] == 'b') 2 else 1)) return error.LeakedError;
        }
    }
}

/// Uploads a file that names the task. S3 rejects every other part, and then the abort too,
/// so each task must keep the error of its own part and the ID of its own upload.
fn upload(parent: *aws.Client, gpa: std.mem.Allocator, task: usize) anyerror!void {
    var client = parent.share();
    defer client.deinit();
    const io = client.http.io;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const key = try std.fmt.allocPrint(a, "{s}-{d}", .{ if (task % 2 == 0) "stored" else "denied", task });
    const file = try Io.Dir.cwd().createFile(io, key, .{ .read = true });
    defer file.close(io);
    try file.writePositionalAll(io, key, 0);
    const bucket = try aws.s3.Bucket.init(&client, a, "examplebucket");
    var leftover: ?[]const u8 = null;
    if (bucket.uploadFile(a, key, file, .{ .leftover_upload_id = &leftover })) |done| {
        if (task % 2 != 0) return error.UnexpectedSuccess;
        if (!std.mem.eql(u8, done.etag, key)) return error.MixedResponse;
    } else |err| {
        if (err != error.Aws or task % 2 == 0) return err;
        const detail = client.last_aws_error orelse return error.MissingErrorDetails;
        if (!std.mem.eql(u8, detail.code, key) or !std.mem.eql(u8, client.last_error, "Forbidden")) return error.LeakedError;
        if (!std.mem.eql(u8, leftover orelse return error.MissingLeftover, key)) return error.MixedResponse;
    }
}

/// Starts with keys the service rejects, then expects the replacement to work.
fn expired(parent: *aws.Client, gpa: std.mem.Allocator) anyerror!void {
    var client = parent.share();
    defer client.deinit();
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    for (0..2) |_| {
        _ = aws.sqs.getQueueUrl(&client, arena.allocator(), "keys") catch |err| {
            if (err != error.Aws or !std.mem.eql(u8, client.last_error, "ExpiredToken")) return err;
            continue;
        };
        return;
    }
    return error.KeysNotReplaced;
}

fn blocked(parent: *aws.Client, gpa: std.mem.Allocator, canceled: *std.atomic.Value(usize)) Io.Cancelable!void {
    var client = parent.share();
    defer client.deinit();
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    _ = aws.sqs.getQueueUrl(&client, arena.allocator(), "slow") catch |err| {
        if (err != error.Canceled) return;
        _ = canceled.fetchAdd(1, .monotonic);
        return error.Canceled;
    };
}

/// Returns once the fixture has received this many `slow` requests in total.
fn held(gpa: std.mem.Allocator, io: Io, count: usize) !void {
    var client = try aws.Client.init(gpa, io, "us-east-1");
    defer client.deinit();
    client.test_port = config.port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    _ = try aws.sqs.getQueueUrl(&client, a, try std.fmt.allocPrint(a, "held-{d}", .{count}));
}

/// Errors from group tasks are kept here, because a group only reports cancellation.
const Failure = struct {
    mutex: Io.Mutex = .init,
    first: ?anyerror = null,
    fn run(self: *Failure, io: Io, result: anyerror!void) void {
        result catch |err| {
            self.mutex.lockUncancelable(io);
            defer self.mutex.unlock(io);
            if (self.first == null) self.first = err;
        };
    }
    fn mix(self: *Failure, client: *aws.Client, gpa: std.mem.Allocator, task: usize) void {
        self.run(client.http.io, mixed(client, gpa, task));
    }
    fn send(self: *Failure, client: *aws.Client, gpa: std.mem.Allocator, task: usize) void {
        self.run(client.http.io, upload(client, gpa, task));
    }
    fn expire(self: *Failure, client: *aws.Client, gpa: std.mem.Allocator) void {
        self.run(client.http.io, expired(client, gpa));
    }
    fn check(self: *Failure) !void {
        if (self.first) |err| return err;
    }
};

pub fn main(init: std.process.Init) !void {
    // std's stack capture locks a mutex and swallows a cancellation that arrives there,
    // so neither the allocator nor the Io implementation may record stack traces.
    _ = init;
    var memory: std.heap.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    var threaded: Io.Threaded = .init(std.heap.smp_allocator, .{});
    const result = run(threaded.io(), memory.allocator());
    threaded.deinit();
    if (memory.deinit() == .leak) return error.ConcurrencyLeak;
    try result;
}

fn run(io: Io, gpa: std.mem.Allocator) !void {
    var client = try aws.Client.init(gpa, io, "us-east-1");
    defer client.deinit();
    client.test_port = config.port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    client.retry_policy = .{ .max_attempts = 2, .base_delay_ms = 0 };
    client.request_slots = .{ .permits = limit };

    var group: Io.Group = .init;
    defer group.cancel(io);
    var failure: Failure = .{};
    for (0..config.rounds) |_| {
        for (0..tasks) |task| try group.concurrent(io, Failure.mix, .{ &failure, &client, gpa, task });
        try group.await(io);
        try failure.check();
    }
    for (0..config.rounds) |_| {
        for (0..tasks) |task| try group.concurrent(io, Failure.send, .{ &failure, &client, gpa, task });
        try group.await(io);
        try failure.check();
    }
    if (client.last_aws_error != null) return error.LeakedError;

    for (0..config.rounds) |_| {
        var source: Source = .{};
        var cache: aws.CredentialCache = .{ .io = io, .allocator = gpa, .source = .{ .context = &source, .resolve = Source.resolve } };
        defer cache.deinit();
        var binding: aws.CredentialCache.Binding = .{ .cache = &cache };
        defer binding.deinit();
        var counted: Counted = .{ .inner = binding.provider() };
        client.credentials = null;
        client.provider = counted.provider();
        for (0..tasks) |_| try group.concurrent(io, Failure.expire, .{ &failure, &client, gpa });
        try group.await(io);
        try failure.check();
        if (source.calls != 2) return error.RepeatedRefresh;
    }
    client.provider = null;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };

    var canceled: std.atomic.Value(usize) = .init(0);
    for (0..config.rounds) |round| {
        for (0..tasks) |_| try group.concurrent(io, blocked, .{ &client, gpa, &canceled });
        // Wait until every slot holds a sent request and the rest of the tasks queue.
        // Canceling std's TCP connect earlier can panic in Debug builds.
        while (client.in_flight.load(.monotonic) < tasks) try io.sleep(.fromMilliseconds(1), .awake);
        try held(gpa, io, (round + 1) * limit);
        if (config.early_deinit) client.deinit();
        group.cancel(io);
        if (client.in_flight.load(.monotonic) != 0 or client.request_slots.permits != limit) return error.SlotLost;
    }
    if (canceled.load(.monotonic) != tasks * config.rounds) return error.CancellationNotPropagated;

    try mixed(&client, gpa, 0);
}
