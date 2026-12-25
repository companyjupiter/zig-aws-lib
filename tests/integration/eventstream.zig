//! Bedrock event streams against a local HTTP fixture; no AWS account required.
const std = @import("std");
const aws = @import("aws");
const config = @import("transport");
const Io = std.Io;
const eq = std.mem.eql;
const request = .{ .messages = [_]u32{} };

/// Tracks the most memory in use at once.
const Peak = struct {
    child: std.mem.Allocator,
    used: std.atomic.Value(usize) = .init(0),
    peak: std.atomic.Value(usize) = .init(0),

    fn allocator(self: *Peak) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = std.mem.Allocator.noResize, .remap = std.mem.Allocator.noRemap, .free = free } };
    }
    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *Peak = @ptrCast(@alignCast(ctx));
        const result = self.child.rawAlloc(len, alignment, ra) orelse return null;
        _ = self.peak.fetchMax(self.used.fetchAdd(len, .monotonic) + len, .monotonic);
        return result;
    }
    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ra: usize) void {
        const self: *Peak = @ptrCast(@alignCast(ctx));
        _ = self.used.fetchSub(memory.len, .monotonic);
        self.child.rawFree(memory, alignment, ra);
    }
};

/// Every stream gives its slot back as soon as it ends or fails.
fn released(client: *aws.Client) !void {
    if (client.request_slots.permits != 2) return error.SlotLost;
}

/// Reads all events and returns how many arrived.
fn drain(client: *aws.Client, gpa: std.mem.Allocator, model: []const u8) !usize {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    var stream = try aws.bedrock.converseStream(client, arena.allocator(), model, request);
    defer stream.deinit();
    var count: usize = 0;
    while (try stream.next(arena.allocator())) |event| : (count += 1) {
        if (event.data != .object) return error.WrongEvent;
        _ = arena.reset(.retain_capacity);
    }
    if (try stream.next(arena.allocator()) != null) return error.EventAfterEnd;
    try released(client);
    return count;
}

/// Expects some events and then this error, which must repeat instead of turning into an end.
fn failure(client: *aws.Client, gpa: std.mem.Allocator, model: []const u8, events: usize, expected: anyerror) !void {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    var stream = try aws.bedrock.converseStream(client, a, model, request);
    defer stream.deinit();
    var count: usize = 0;
    const err = while (stream.next(a)) |event| : (count += 1) {
        if (event == null) return error.MissingStreamError;
    } else |err| err;
    if (err != expected) {
        std.debug.print("{s}: {t} after {d} events\n", .{ model, err, count });
        return error.WrongStreamError;
    }
    if (count != events) return error.WrongEventCount;
    if (stream.next(a)) |_| return error.ErrorNotRepeated else |again| if (again != err) return error.ErrorNotRepeated;
    if ((client.last_aws_error != null) != (err == error.Aws)) return error.WrongErrorDetails;
    try released(client);
}

const Reader = struct {
    waiting: std.atomic.Value(bool) = .init(false),
    result: ?anyerror = null,

    fn run(self: *Reader, client: *aws.Client, gpa: std.mem.Allocator) void {
        self.read(client, gpa) catch |err| {
            self.result = err;
        };
    }
    fn read(self: *Reader, client: *aws.Client, gpa: std.mem.Allocator) !void {
        var arena = std.heap.ArenaAllocator.init(gpa);
        defer arena.deinit();
        var stream = try aws.bedrock.converseStream(client, arena.allocator(), "cancel", request);
        defer stream.deinit();
        _ = try stream.next(arena.allocator());
        self.waiting.store(true, .release);
        _ = try stream.next(arena.allocator());
    }
};

pub fn main() !void {
    // As in concurrency.zig, stack traces could swallow the cancellation.
    var memory: std.heap.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    var threaded: Io.Threaded = .init(std.heap.smp_allocator, .{});
    const result = run(threaded.io(), memory.allocator());
    threaded.deinit();
    if (memory.deinit() == .leak) return error.Leak;
    try result;
}

fn run(io: Io, gpa: std.mem.Allocator) !void {
    var tracked: Peak = .{ .child = gpa };
    var client = try aws.Client.init(tracked.allocator(), io, "us-east-1");
    defer client.deinit();
    client.test_port = config.port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    client.retry_policy.base_delay_ms = 0;
    client.request_slots = .{ .permits = 2 };
    // No case may wait this long.
    client.timeout_policy = .{ .attempt_ms = 10_000 };
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();

    {
        var stream = try aws.bedrock.converseStream(&client, a, "first", request);
        defer stream.deinit();
        const first = (try stream.next(a)) orelse return error.MissingEvent;
        if (!eq(u8, first.type, "messageStart") or !eq(u8, first.data.object.get("role").?.string, "assistant")) return error.WrongEvent;
        if (client.request_slots.permits != 1 or client.in_flight.load(.monotonic) != 1) return error.StreamNotCounted;
        // The server sends the rest only after this request.
        var other = client.share();
        defer other.deinit();
        _ = try aws.sqs.getQueueUrl(&other, a, "seen");
        const delta = (try stream.next(a)) orelse return error.MissingEvent;
        if (!eq(u8, delta.data.object.get("delta").?.object.get("text").?.string, "Hi")) return error.WrongEvent;
        if (!eq(u8, (try stream.next(a)).?.type, "messageStop") or !eq(u8, (try stream.next(a)).?.type, "metadata")) return error.WrongEvent;
        if (try stream.next(a) != null) return error.EventAfterEnd;
        // The first event outlives later calls, because it belongs to the allocator.
        if (!eq(u8, first.type, "messageStart")) return error.WrongEvent;
        try released(&client);
    }
    std.debug.print("PASS first event before the last\n", .{});

    {
        var stream = try aws.bedrock.invokeModelWithResponseStream(&client, a, "chunks", request);
        defer stream.deinit();
        for (0..3) |number| {
            const event = (try stream.next(a)) orelse return error.MissingEvent;
            if (!eq(u8, event.type, "chunk") or event.data.object.get("n").?.integer != number) return error.WrongEvent;
        }
        if (try stream.next(a) != null) return error.EventAfterEnd;
        var empty = try aws.bedrock.invokeModelWithResponseStream(&client, a, "chunks-empty", request);
        defer empty.deinit();
        if (empty.next(a)) |_| return error.MissingStreamError else |err| if (err != error.UnexpectedEndOfStream) return err;
    }
    if (try drain(&client, gpa, "sized") != 4) return error.WrongEventCount;
    // Complete streams give their connection back: one for the streams and one for the queue.
    if (client.http.connection_pool.free_len != 2) return error.ConnectionNotReused;

    try failure(&client, gpa, "exception", 2, error.Aws);
    const detail = client.last_aws_error.?;
    if (detail.status != 429 or !eq(u8, detail.code, "ThrottlingException") or !eq(u8, detail.request_id.?, "stream-id") or !detail.retryable or detail.attempts != 1) return error.WrongErrorDetails;
    try failure(&client, gpa, "error", 1, error.Aws);
    if (client.last_aws_error.?.status != 500 or !eq(u8, client.last_aws_error.?.code, "InternalFailure")) return error.WrongErrorDetails;
    if (aws.bedrock.converseStream(&client, a, "rejected", request)) |_| return error.MissingStreamError else |err| if (err != error.Aws) return err;
    if (client.last_aws_error.?.status != 429 or !eq(u8, client.last_aws_error.?.request_id.?, "error-id")) return error.WrongErrorDetails;
    try released(&client);
    std.debug.print("PASS stream errors\n", .{});

    try failure(&client, gpa, "corrupt", 1, error.EventChecksumMismatch);
    try failure(&client, gpa, "bad-json", 1, error.SyntaxError);
    for ([_][]const u8{ "cut-message", "cut-chunk" }) |model| try failure(&client, gpa, model, 1, error.UnexpectedEndOfStream);
    try failure(&client, gpa, "cut-between", 3, error.UnexpectedEndOfStream);
    try failure(&client, gpa, "no-final", 2, error.UnexpectedEndOfStream);
    try failure(&client, gpa, "unframed", 3, error.UnexpectedEndOfStream);
    std.debug.print("PASS incomplete streams\n", .{});

    {
        var stream = try aws.bedrock.converseStream(&client, a, "early", request);
        _ = try stream.next(a);
        stream.deinit();
        try released(&client);
        if (client.in_flight.load(.monotonic) != 0) return error.StreamNotCounted;
    }
    {
        var reader: Reader = .{};
        var group: Io.Group = .init;
        defer group.cancel(io);
        try group.concurrent(io, Reader.run, .{ &reader, &client, gpa });
        while (!reader.waiting.load(.acquire)) try io.sleep(.fromMilliseconds(1), .awake);
        try io.sleep(.fromMilliseconds(20), .awake);
        const started = Io.Timestamp.now(io, .awake);
        group.cancel(io);
        if (started.durationTo(Io.Timestamp.now(io, .awake)).toMilliseconds() > 2_000) return error.SlowCancellation;
        if ((reader.result orelse return error.CancellationNotPropagated) != error.Canceled) return error.CancellationNotPropagated;
        try released(&client);
    }
    std.debug.print("PASS early stop and cancellation\n", .{});

    // The attempt limit covers each wait, so a steady stream may take longer in total.
    client.timeout_policy = .{ .attempt_ms = 800 };
    if (try drain(&client, gpa, "steady") != 13) return error.WrongEventCount;
    client.timeout_policy = .{ .attempt_ms = 200 };
    try failure(&client, gpa, "idle", 1, error.AwsTimeout);
    if (aws.bedrock.converseStream(&client, a, "headers", request)) |_| return error.MissingStreamError else |err| if (err != error.AwsTimeout) return err;
    try released(&client);
    client.timeout_policy = .{ .attempt_ms = 10_000, .total_ms = 500 };
    {
        var stream = try aws.bedrock.converseStream(&client, a, "total", request);
        defer stream.deinit();
        var count: usize = 0;
        const err = while (stream.next(a)) |event| : (count += 1) {
            if (event == null) return error.MissingStreamError;
        } else |err| err;
        if (err != error.AwsDeadlineExceeded) return error.WrongStreamError;
        if (count == 0) return error.WrongEventCount;
        try released(&client);
    }
    std.debug.print("PASS stream limits\n", .{});

    client.timeout_policy = .{ .attempt_ms = 10_000 };
    var peaks: [2]usize = undefined;
    inline for (.{ 100, config.long }, &peaks) |events, *peak| {
        tracked.peak.store(0, .monotonic);
        if (try drain(&client, tracked.allocator(), std.fmt.comptimePrint("long-{d}", .{events})) != events + 3) return error.WrongEventCount;
        peak.* = tracked.peak.load(.monotonic);
    }
    std.debug.print("peak bytes: {any}\n", .{peaks});
    if (peaks[1] > peaks[0] + 4096) return error.MemoryGrows;
    std.debug.print("PASS constant memory\n", .{});
}
