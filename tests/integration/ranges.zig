//! Local parallel range download checks. The server records every request for ranges.py.
const std = @import("std");
const aws = @import("aws");
const Io = std.Io;
const S = []const u8;
const MiB = 1024 * 1024;
const Options = aws.s3.Bucket.ParallelDownloadOptions;
const four: Options = .{ .range_size = MiB, .parallel = 4 };

fn expectError(expected: anyerror, result: anytype) !void {
    if (result) |_| return error.UnexpectedSuccess else |err| if (err != expected) return err;
}

fn canceled(bucket: aws.s3.Bucket, a: std.mem.Allocator, dir: Io.Dir, result: *anyerror) void {
    if (bucket.downloadFile(a, "held", dir, "held.bin", four)) |_| {} else |err| result.* = err;
}

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    // std's stack capture can lose a cancellation, so nothing here may record stack traces.
    var memory: std.heap.DebugAllocator(.{ .stack_trace_frames = 0, .enable_memory_limit = true }) = .init;
    memory.requested_memory_limit = 2 * MiB; // Far below the 40 MiB object and its 8 MiB ranges.
    var threaded: Io.Threaded = .init(std.heap.smp_allocator, .{});
    const result = run(a, threaded.io(), memory.allocator(), args.len > 1);
    threaded.deinit();
    if (memory.deinit() == .leak) return error.DownloadLeak;
    try result;
}

fn run(a: std.mem.Allocator, io: Io, gpa: std.mem.Allocator, disk_failure: bool) !void {
    var client = try aws.Client.init(gpa, io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    client.retry_policy.base_delay_ms = 0;
    const bucket = try aws.s3.Bucket.init(&client, a, "examplebucket");
    const dir = try Io.Dir.cwd().openDir(io, "out", .{});
    defer dir.close(io);
    if (disk_failure) {
        if (bucket.downloadFile(a, "exact", dir, "disk.bin", four)) |_| return error.DiskFailureMissed else |err| switch (err) {
            error.FileTooBig, error.NoSpaceLeft, error.DiskQuota => return,
            else => return err,
        }
    }

    // Rejected locally: the server sees none of these.
    try expectError(error.InvalidRange, bucket.downloadFile(a, "local", dir, "local.bin", .{ .range_size = 0 }));
    try expectError(error.InvalidParallelism, bucket.downloadFile(a, "local", dir, "local.bin", .{ .parallel = 0 }));

    var digest: [32]u8 = undefined;
    _ = try std.fmt.hexToBytes(&digest, @import("transport").sha256);
    var checked = four;
    checked.expected_sha256 = digest;
    if (try bucket.downloadFile(a, "large", dir, "large.bin", checked) != 8 * MiB + 31) return error.WrongSize;
    if (try bucket.downloadFile(a, "exact", dir, "exact.bin", four) != 4 * MiB) return error.WrongSize;
    if (try bucket.downloadFile(a, "small", dir, "small.bin", four) != 7) return error.WrongSize;
    var nothing = four;
    nothing.max_bytes = 0;
    std.crypto.hash.sha2.Sha256.hash("", &digest, .{});
    nothing.expected_sha256 = digest;
    if (try bucket.downloadFile(a, "empty", dir, "empty.bin", nothing) != 0) return error.WrongSize;
    if (try bucket.downloadFile(a, "huge", dir, "huge.bin", .{}) != 40 * MiB) return error.WrongSize;

    // One range is cut off and another gets a 503. Only these two are requested again.
    _ = try bucket.downloadFile(a, "flaky", dir, "flaky.bin", four);
    if (bucket.downloadFile(a, "truncated", dir, "truncated.bin", four)) |_| return error.PartialDownloadAccepted else |err| switch (err) {
        error.UnexpectedEndOfStream, error.ReadFailed, error.EndOfStream => {},
        else => return err,
    }
    // S3 answers 412 once the object is replaced. The second server ignores If-Match.
    expectError(error.ObjectChanged, bucket.downloadFile(a, "replaced", dir, "replaced.bin", four)) catch return error.ReplacementAccepted;
    if ((client.last_aws_error orelse return error.MissingErrorDetails).status != 412) return error.WrongErrorDetails;
    expectError(error.ObjectChanged, bucket.downloadFile(a, "swapped", dir, "swapped.bin", four)) catch return error.ReplacementAccepted;
    expectError(error.ObjectChanged, bucket.downloadFile(a, "resized", dir, "resized.bin", four)) catch return error.ReplacementAccepted;
    expectError(error.InvalidContentRange, bucket.downloadFile(a, "shifted", dir, "shifted.bin", four)) catch return error.WrongRangeAccepted;
    try expectError(error.RangeNotHonored, bucket.downloadFile(a, "ignored", dir, "ignored.bin", four));
    try expectError(error.StreamTooLong, bucket.downloadFile(a, "long", dir, "long.bin", four));
    try expectError(error.MissingETag, bucket.downloadFile(a, "untagged", dir, "untagged.bin", four));
    try expectError(error.Aws, bucket.downloadFile(a, "denied", dir, "denied.bin", four));
    if (!std.mem.eql(u8, (client.last_aws_error orelse return error.MissingErrorDetails).code, "AccessDenied")) return error.WrongErrorDetails;

    expectError(error.ChecksumMismatch, bucket.downloadFile(a, "exact", dir, "corrupt.bin", checked)) catch return error.CorruptFileAccepted;
    var limited = four;
    limited.max_bytes = 4 * MiB - 1;
    try expectError(error.StreamTooLong, bucket.downloadFile(a, "limited", dir, "limited.bin", limited));
    try dir.writeFile(io, .{ .sub_path = "existing.bin", .data = "preserve" });
    try expectError(error.PathAlreadyExists, bucket.downloadFile(a, "small", dir, "existing.bin", four));

    // Canceled once the server holds four ranges, so no connection is still opening.
    var watcher = client.share();
    defer watcher.deinit();
    const other = try aws.s3.Bucket.init(&watcher, a, "examplebucket");
    var result: anyerror = error.UnexpectedSuccess;
    var group: Io.Group = .init;
    defer group.cancel(io);
    try group.concurrent(io, canceled, .{ bucket, a, dir, &result });
    _ = try other.headObject(a, "watch");
    group.cancel(io);
    if (result != error.Canceled) return error.CancellationNotPropagated;

    // One request slot serves eight tasks. A deadlock fails here instead of hanging.
    var narrow = try aws.Client.init(gpa, io, "us-east-1");
    defer narrow.deinit();
    narrow.test_port = client.test_port;
    narrow.credentials = client.credentials;
    narrow.request_slots = .{ .permits = 1 };
    narrow.timeout_policy.total_ms = 20_000;
    _ = try (try aws.s3.Bucket.init(&narrow, a, "examplebucket")).downloadFile(a, "slots", dir, "slots.bin", .{ .range_size = MiB, .parallel = 8 });
}
