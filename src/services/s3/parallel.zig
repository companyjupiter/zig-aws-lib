//! Runs the pieces of one S3 transfer in parallel. Each task has its own client share.
const std = @import("std");
const api = @import("../../core/client.zig");
const Allocator = std.mem.Allocator;
const Io = std.Io;

/// How long pieces in progress may take to finish after another one fails, before they are
/// canceled. Closing a connection does not stop S3 from storing a part it already received,
/// and std 0.17.1 can panic in Debug builds when a connect is interrupted.
const grace: Io.Duration = .fromSeconds(5);

/// Tasks to start for a transfer. More than one per piece would only waste buffers.
pub fn width(parallel: usize, pieces: usize) !usize {
    if (parallel == 0) return error.InvalidParallelism;
    return @min(parallel, pieces);
}

/// Calls `job.piece(client, scratch, buffer, index)` for every index below `pieces`, on `tasks`
/// tasks that split `buffer` evenly. `scratch` is reset before each piece.
///
/// After a failure no new piece starts. Every task has finished when this returns the first
/// error, and `client` then holds the AWS details of that error. The client's allocator and
/// `job` must be safe to use from several tasks.
pub fn run(client: *api.Client, pieces: usize, tasks: usize, buffer: []u8, job: anytype) anyerror!void {
    const Job = @TypeOf(job);
    const Worker = struct {
        client: api.Client,
        buffer: []u8,
        next: *std.atomic.Value(usize),
        pieces: usize,
        job: Job,

        const Self = @This();
        const Finished = struct { *Self, anyerror!void };

        fn start(w: *Self) Finished {
            return .{ w, w.work() };
        }
        fn work(w: *Self) anyerror!void {
            var scratch = std.heap.ArenaAllocator.init(w.client.http.allocator);
            defer scratch.deinit();
            while (true) {
                const index = w.next.fetchAdd(1, .monotonic);
                if (index >= w.pieces) return;
                _ = scratch.reset(.retain_capacity);
                try w.job.piece(&w.client, scratch.allocator(), w.buffer, index);
            }
        }
    };
    const Event = union(enum) { finished: Worker.Finished, expired: Io.Cancelable!void };
    const io = client.http.io;
    const gpa = client.http.allocator;
    const workers = try gpa.alloc(Worker, tasks);
    defer gpa.free(workers);
    const events = try gpa.alloc(Event, tasks + 1);
    defer gpa.free(events);
    var next: std.atomic.Value(usize) = .init(0);
    for (workers, 0..) |*w, i| w.* = .{
        .client = client.share(),
        .buffer = buffer[i * (buffer.len / tasks) ..][0 .. buffer.len / tasks],
        .next = &next,
        .pieces = pieces,
        .job = job,
    };
    defer for (workers) |*w| w.client.deinit();

    var race = Io.Select(Event).init(io, events);
    // A cancellation can be lost in std, so the tasks must also run out of pieces.
    defer {
        next.store(pieces, .monotonic);
        race.cancelDiscard();
    }
    for (workers) |*w| try race.concurrent(.finished, Worker.start, .{w});
    var failure: ?anyerror = null;
    var running = tasks;
    while (running > 0) {
        const event = race.await() catch |err| {
            if (failure == null) return err;
            io.recancel();
            break;
        };
        if (event == .expired) break;
        running -= 1;
        const w, const result = event.finished;
        result catch |err| if (failure == null) {
            failure = err;
            next.store(pieces, .monotonic);
            // The details move with the arena that owns them.
            std.mem.swap(?std.heap.ArenaAllocator, &client.error_arena, &w.client.error_arena);
            client.last_aws_error = w.client.last_aws_error;
            client.last_error = w.client.last_error;
            race.concurrent(.expired, Io.sleep, .{ io, grace, .awake }) catch break;
        };
    }
    if (failure) |err| return err;
}

test "S3 parallel transfers need at least one task and never more than one per piece" {
    try std.testing.expectError(error.InvalidParallelism, width(0, 8));
    try std.testing.expectEqual(4, try width(4, 8));
    try std.testing.expectEqual(2, try width(4, 2));
}

test "S3 parallel transfers stop after a failure and wait for the pieces in progress" {
    const testing = std.testing;
    const Job = struct {
        failed: Io.Event = .unset,
        others: Io.Semaphore = .{},
        started: std.atomic.Value(usize) = .init(0),
        finished: std.atomic.Value(usize) = .init(0),

        pub fn piece(job: *@This(), client: *api.Client, _: Allocator, buffer: []u8, index: usize) !void {
            const io = client.http.io;
            _ = job.started.fetchAdd(1, .monotonic);
            if (index == 1) {
                for (0..2) |_| try job.others.wait(io);
                client.last_error = "SlowDown";
                job.failed.set(io);
                return error.Aws;
            }
            @memset(buffer, @intCast(index));
            job.others.post(io);
            try job.failed.wait(io);
            try io.sleep(.fromMilliseconds(20), .awake);
            for (buffer) |byte| if (byte != index) return error.SharedBuffer;
            _ = job.finished.fetchAdd(1, .monotonic);
        }
    };
    var client = try api.Client.init(testing.allocator, testing.io, "us-east-1");
    defer client.deinit();
    var buffer: [12]u8 = undefined;
    var job: Job = .{};
    try testing.expectError(error.Aws, run(&client, 100, 3, &buffer, &job));
    try testing.expectEqualStrings("SlowDown", client.last_error);
    try testing.expectEqual(3, job.started.raw);
    try testing.expectEqual(2, job.finished.raw);
}
