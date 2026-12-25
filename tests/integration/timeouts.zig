//! Local HTTP timeout and cancellation checks; no AWS account required.
const std = @import("std");
const aws = @import("aws");
const Io = std.Io;

const SlowProvider = struct {
    entered: std.atomic.Value(bool) = .init(false),
    fn resolve(ctx: *anyopaque, io: Io, _: i64) anyerror!aws.Credentials {
        const state: *SlowProvider = @ptrCast(@alignCast(ctx));
        state.entered.store(true, .release);
        try io.sleep(.fromMilliseconds(300), .awake);
        return .{ .access_key = "TEST", .secret = "fixture" };
    }
};

const CancelState = struct {
    entered: std.atomic.Value(bool) = .init(false),
    canceled: std.atomic.Value(bool) = .init(false),
    fn random(_: ?*anyopaque, _: Io) u64 {
        return 999;
    }
    fn sleep(ctx: ?*anyopaque, io: Io, _: u64) anyerror!void {
        const state: *CancelState = @ptrCast(@alignCast(ctx.?));
        state.entered.store(true, .release);
        try io.sleep(.fromSeconds(10), .awake);
    }
    fn request(client: *aws.Client, a: std.mem.Allocator, state: *CancelState, name: []const u8) void {
        _ = aws.sqs.getQueueUrl(client, a, name) catch |err| {
            state.canceled.store(err == error.Canceled, .release);
            return;
        };
    }
};

fn cancelAndCheck(client: *aws.Client, a: std.mem.Allocator, io: Io, state: *CancelState, name: []const u8) !void {
    var group: Io.Group = .init;
    try group.concurrent(io, CancelState.request, .{ client, a, state, name });
    for (0..300) |_| {
        if (state.entered.load(.acquire)) break;
        try io.sleep(.fromMilliseconds(10), .awake);
    } else {
        group.cancel(io);
        return error.BackoffNotReached;
    }
    group.cancel(io);
    if (!state.canceled.load(.acquire)) return error.CancellationNotPropagated;
    if (client.last_aws_error != null) return error.StaleCancellationError;
}

pub fn main(init: std.process.Init) !void {
    var memory: std.heap.DebugAllocator(.{}) = .init;
    const result = run(init, memory.allocator());
    if (memory.deinit() == .leak) return error.TimeoutLeak;
    try result;
}

fn run(init: std.process.Init, allocator: std.mem.Allocator) !void {
    const a = init.arena.allocator();
    var client = try aws.Client.init(allocator, init.io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    client.retry_policy.max_attempts = 1;
    client.timeout_policy.total_ms = 0;
    if (aws.sqs.getQueueUrl(&client, a, "zero-total")) |_| return error.ZeroDeadlineMissed else |err| if (err != error.AwsDeadlineExceeded) return err;
    client.timeout_policy = .{ .attempt_ms = 0 };
    if (aws.sqs.getQueueUrl(&client, a, "zero-attempt")) |_| return error.ZeroAttemptMissed else |err| if (err != error.AwsTimeout) return err;
    client.timeout_policy = .{ .attempt_ms = 100 };
    if (aws.sqs.getQueueUrl(&client, a, "headers")) |_| return error.AttemptDeadlineMissed else |err| if (err != error.AwsTimeout) return err;
    if (aws.sqs.getQueueUrl(&client, a, "partial")) |_| return error.ReadDeadlineMissed else |err| if (err != error.AwsTimeout) return err;
    client.credentials = null;
    if (aws.sts.assumeRoleWithWebIdentity(&client, a, .{ .arn = "arn:aws:iam::123456789012:role/demo", .session_name = "demo" }, "test-token")) |_| return error.WebDeadlineMissed else |err| if (err != error.AwsTimeout) return err;
    var provider: SlowProvider = .{};
    client.provider = .{ .context = &provider, .resolve = SlowProvider.resolve };
    client.timeout_policy = .{ .attempt_ms = 100 };
    if (aws.sqs.getQueueUrl(&client, a, "no-network")) |_| return error.ProviderAttemptMissed else |err| if (err != error.AwsTimeout) return err;
    if (!provider.entered.load(.acquire)) return error.ProviderNotReached;
    provider = .{};
    client.timeout_policy = .{ .total_ms = 100 };
    if (aws.sqs.getQueueUrl(&client, a, "no-network")) |_| return error.ProviderDeadlineMissed else |err| if (err != error.AwsDeadlineExceeded) return err;
    if (!provider.entered.load(.acquire)) return error.ProviderNotReached;
    client.provider = null;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    client.timeout_policy = .{ .attempt_ms = 2_000, .total_ms = 100 };
    if (aws.sqs.getQueueUrl(&client, a, "total")) |_| return error.TotalDeadlineMissed else |err| if (err != error.AwsDeadlineExceeded) return err;
    client.retry_policy = .{ .max_attempts = 3, .base_delay_ms = 1000, .max_delay_ms = 1000, .random = CancelState.random };
    if (aws.sqs.getQueueUrl(&client, a, "backoff")) |_| return error.BackoffDeadlineMissed else |err| if (err != error.AwsDeadlineExceeded) return err;
    if (client.last_aws_error != null) return error.StaleDeadlineError;
    client.timeout_policy = .{ .attempt_ms = 2_000 };
    var state: CancelState = .{};
    client.retry_policy = .{ .max_attempts = 3, .base_delay_ms = 1000, .max_delay_ms = 1000, .context = &state, .random = CancelState.random, .sleep_ms = CancelState.sleep };
    try cancelAndCheck(&client, a, init.io, &state, "cancel");
    state = .{};
    client.timeout_policy.total_ms = 5_000;
    try cancelAndCheck(&client, a, init.io, &state, "cancelTotal");
    client.retry_policy = .{ .max_attempts = 1 };
    if (!std.mem.eql(u8, try aws.sqs.getQueueUrl(&client, a, "healthy"), "jobs")) return error.ReuseFailed;
    // The server stops reading, so this request ends halfway through its body.
    client.timeout_policy = .{ .attempt_ms = 200 };
    const bucket = try aws.s3.Bucket.init(&client, a, "examplebucket");
    if (bucket.putBytes(a, "unread", try a.alloc(u8, 16 * 1024 * 1024), .{})) |_| return error.AttemptDeadlineMissed else |err| if (err != error.AwsTimeout) return err;
    client.timeout_policy = .{ .attempt_ms = 2_000 };
    _ = aws.sqs.getQueueUrl(&client, a, "healthy") catch return error.HalfSentConnectionReused;
}
