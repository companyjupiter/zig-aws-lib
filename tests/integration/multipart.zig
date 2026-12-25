//! Local multipart upload checks. The server records every request for multipart.py.
const std = @import("std");
const aws = @import("aws");
const Io = std.Io;
const S = []const u8;
const MiB = 1024 * 1024;

const Canceled = struct {
    entered: std.atomic.Value(bool) = .init(false),
    result: ?anyerror = null,

    fn random(_: ?*anyopaque, _: Io) u64 {
        return 0;
    }
    // The task is canceled during its first backoff.
    fn sleep(ctx: ?*anyopaque, io: Io, _: u64) anyerror!void {
        const state: *Canceled = @ptrCast(@alignCast(ctx.?));
        state.entered.store(true, .release);
        try io.sleep(.fromSeconds(1), .awake);
    }
    fn upload(bucket: aws.s3.Bucket, a: std.mem.Allocator, key: S, file: Io.File, state: *Canceled) void {
        if (bucket.uploadFile(a, key, file, .{ .part_size = 5 * MiB })) |_| {} else |err| state.result = err;
    }
    fn check(bucket: aws.s3.Bucket, a: std.mem.Allocator, key: S, file: Io.File) anyerror {
        const io = bucket.client.http.io;
        var state: Canceled = .{};
        const policy = bucket.client.retry_policy;
        defer bucket.client.retry_policy = policy;
        bucket.client.retry_policy = .{ .context = &state, .random = random, .sleep_ms = sleep };
        var group: Io.Group = .init;
        group.concurrent(io, upload, .{ bucket, a, key, file, &state }) catch |err| return err;
        for (0..1000) |_| {
            if (state.entered.load(.acquire)) break;
            io.sleep(.fromMilliseconds(10), .awake) catch |err| return err;
        }
        group.cancel(io);
        return state.result orelse error.CancellationMissed;
    }
};

/// Counts live and peak bytes requested through the client's allocator.
const Meter = struct {
    child: std.mem.Allocator,
    live: std.atomic.Value(usize) = .init(0),
    peak: std.atomic.Value(usize) = .init(0),

    fn allocator(m: *Meter) std.mem.Allocator {
        return .{ .ptr = m, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }
    fn change(m: *Meter, before: usize, after: usize) void {
        const live = m.live.fetchAdd(after -% before, .monotonic) +% after -% before;
        _ = m.peak.fetchMax(live, .monotonic);
    }
    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        const m: *Meter = @ptrCast(@alignCast(ctx));
        const result = m.child.rawAlloc(len, alignment, ra) orelse return null;
        m.change(0, len);
        return result;
    }
    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, len: usize, ra: usize) bool {
        const m: *Meter = @ptrCast(@alignCast(ctx));
        if (!m.child.rawResize(memory, alignment, len, ra)) return false;
        m.change(memory.len, len);
        return true;
    }
    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, len: usize, ra: usize) ?[*]u8 {
        const m: *Meter = @ptrCast(@alignCast(ctx));
        const result = m.child.rawRemap(memory, alignment, len, ra) orelse return null;
        m.change(memory.len, len);
        return result;
    }
    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ra: usize) void {
        const m: *Meter = @ptrCast(@alignCast(ctx));
        m.child.rawFree(memory, alignment, ra);
        m.change(memory.len, 0);
    }
};

pub fn main(init: std.process.Init) !void {
    var memory: std.heap.DebugAllocator(.{}) = .init;
    var meter: Meter = .{ .child = memory.allocator() };
    const result = run(init, &meter);
    if (memory.deinit() == .leak) return error.UploadLeak;
    try result;
}

fn expectError(expected: anyerror, result: anytype) !void {
    if (result) |_| return error.UnexpectedSuccess else |err| if (err != expected) return err;
}

fn run(init: std.process.Init, meter: *Meter) !void {
    const a = init.arena.allocator();
    const io = init.io;
    var client = try aws.Client.init(meter.allocator(), io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    client.retry_policy.base_delay_ms = 0;
    const bucket = try aws.s3.Bucket.init(&client, a, "examplebucket");
    const dir = Io.Dir.cwd();
    const file = try dir.openFile(io, "small.bin", .{}); // 11 MiB: two full parts and a short one.
    defer file.close(io);
    const options: aws.s3.Bucket.UploadFileOptions = .{ .part_size = 5 * MiB };

    // Rejected locally: the server sees none of these.
    try expectError(error.InvalidPartSize, bucket.uploadFile(a, "local", file, .{ .part_size = 5 * MiB - 1 }));
    try expectError(error.InvalidPartSize, bucket.uploadFile(a, "local", file, .{ .part_size = 5 * 1024 * MiB + 1 }));
    try expectError(error.InvalidKeyId, bucket.uploadFile(a, "local", file, .{ .encryption = .{ .kms = "" } }));
    try expectError(error.InvalidKey, bucket.uploadFile(a, "", file, .{}));
    try expectError(error.InvalidPartNumber, bucket.uploadPart(a, "local", "id", 0, "x"));
    try expectError(error.InvalidPartNumber, bucket.uploadPart(a, "local", "id", 10_001, "x"));
    try expectError(error.InvalidUploadId, bucket.uploadPart(a, "local", "", 1, "x"));
    try expectError(error.InvalidUploadId, bucket.abortMultipartUpload(a, "local", ""));
    try expectError(error.InvalidPartCount, bucket.completeMultipartUpload(a, "local", "id", &.{}, .{}));
    const huge = try dir.openFile(io, "huge.bin", .{}); // Sparse, one byte over 10,000 parts.
    defer huge.close(io);
    try expectError(error.InvalidPartCount, bucket.uploadFile(a, "local", huge, options));

    // The peak must not follow the file size. The first upload also warms up the connection.
    if (!std.mem.eql(u8, (try bucket.uploadFile(a, "small", file, options)).etag, "\"done\"")) return error.WrongETag;
    meter.peak.store(0, .monotonic);
    _ = try bucket.uploadFile(a, "small", file, options);
    const small_peak = meter.peak.load(.monotonic);
    const large = try dir.openFile(io, "large.bin", .{}); // 80 MiB
    defer large.close(io);
    meter.peak.store(0, .monotonic);
    _ = try bucket.uploadFile(a, "large", large, options);
    const large_peak = meter.peak.load(.monotonic);
    if (large_peak > small_peak + 256 * 1024 or large_peak > 5 * MiB + 512 * 1024) {
        std.debug.print("peak {d} then {d}\n", .{ small_peak, large_peak });
        return error.MemoryGrowsWithFile;
    }

    const empty = try dir.openFile(io, "empty.bin", .{});
    defer empty.close(io);
    _ = try bucket.uploadFile(a, "empty", empty, .{});
    _ = try bucket.uploadFile(a, "options", file, .{ .part_size = 5 * MiB, .once = true, .mtime = "123", .encryption = .{ .kms = "alias/demo" } });

    // One part fails twice, once as a 503 and once as a dropped connection.
    _ = try bucket.uploadFile(a, "flaky", file, options);
    // A completion error inside HTTP 200, first temporary, then permanent.
    _ = try bucket.uploadFile(a, "late", file, options);
    var leftover: ?S = "stale";
    try expectError(error.Aws, bucket.uploadFile(a, "broken", file, .{ .part_size = 5 * MiB, .leftover_upload_id = &leftover }));
    if (leftover != null) return error.UnexpectedLeftover;
    const late = client.last_aws_error orelse return error.MissingErrorDetails;
    if (!std.mem.eql(u8, late.code, "InternalError") or !std.mem.eql(u8, late.request_id orelse "", "embedded") or late.attempts != 3) return error.WrongErrorDetails;

    // The original failure survives the cleanup, whether or not the abort works.
    try expectError(error.Aws, bucket.uploadFile(a, "denied", file, .{ .part_size = 5 * MiB, .leftover_upload_id = &leftover }));
    if (leftover != null) return error.UnexpectedLeftover;
    if (!std.mem.eql(u8, client.last_error, "AccessDenied") or (client.last_aws_error orelse return error.OriginalErrorLost).status != 403) return error.OriginalErrorLost;
    try expectError(error.Aws, bucket.uploadFile(a, "stuck", file, .{ .part_size = 5 * MiB, .leftover_upload_id = &leftover }));
    if (!std.mem.eql(u8, leftover orelse return error.MissingLeftover, "id+/=stuck")) return error.WrongLeftover;
    if (!std.mem.eql(u8, client.last_error, "AccessDenied") or (client.last_aws_error orelse return error.OriginalErrorLost).status != 403) return error.OriginalErrorLost;
    try expectError(error.Aws, bucket.uploadFile(a, "gone", file, .{ .part_size = 5 * MiB, .leftover_upload_id = &leftover }));
    if (leftover != null) return error.UnexpectedLeftover;

    // Canceled while a part waits to be retried, then while the abort does.
    if (Canceled.check(bucket, a, "cancel", file) != error.Canceled) return error.CancellationNotPropagated;
    if (Canceled.check(bucket, a, "interrupted", file) != error.Aws) return error.OriginalErrorLost;

    // The low-level calls accept parts sent in any order, and complete them by number.
    const id = try bucket.createMultipartUpload(a, "manual", .{});
    const last = try bucket.uploadPart(a, "manual", id, 2, "tail");
    const first = try bucket.uploadPart(a, "manual", id, 1, try dir.readFileAlloc(io, "first.bin", a, .limited(6 * MiB)));
    try expectError(error.InvalidPartOrder, bucket.completeMultipartUpload(a, "manual", id, &.{ last, first }, .{}));
    _ = try bucket.completeMultipartUpload(a, "manual", id, &.{ first, last }, .{});
}
