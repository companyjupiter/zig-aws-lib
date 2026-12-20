//! Local verified-download checks. The output directory is a disposable fixture.
const std = @import("std");
const aws = @import("aws");
const Io = std.Io;

const CanceledDownload = struct {
    canceled: std.atomic.Value(bool) = .init(false),
    fn run(bucket: aws.s3.Bucket, a: std.mem.Allocator, dir: Io.Dir, state: *CanceledDownload) void {
        _ = bucket.downloadVerifiedFile(a, "cancel", dir, "cancel.bin", .{}) catch |err| {
            state.canceled.store(err == error.Canceled, .release);
            return;
        };
    }
};

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const a = init.arena.allocator();
    const io = init.io;
    var memory: std.heap.DebugAllocator(.{}) = .init;
    const result = run(a, io, memory.allocator(), args.len > 1);
    if (memory.deinit() == .leak) return error.DownloadLeak;
    try result;
}

fn run(a: std.mem.Allocator, io: Io, allocator: std.mem.Allocator, disk_failure: bool) !void {
    var client = try aws.Client.init(allocator, io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    client.retry_policy.max_attempts = 1;
    const bucket = try aws.s3.Bucket.init(&client, a, "examplebucket");
    const dir = try Io.Dir.cwd().openDir(io, "out", .{});
    defer dir.close(io);
    if (disk_failure) {
        if (bucket.downloadVerifiedFile(a, "large", dir, "disk.bin", .{})) |_| return error.DiskFailureMissed else |err| switch (err) {
            error.FileTooBig, error.NoSpaceLeft, error.DiskQuota => {},
            else => return err,
        }
        return;
    }
    const large = try bucket.downloadVerifiedFile(a, "large", dir, "large.bin", .{});
    if (large != 9 * 1024 * 1024 + 31) return error.BadLargeSize;
    if (try bucket.downloadVerifiedFile(a, "empty", dir, "empty.bin", .{ .max_bytes = 0 }) != 0) return error.BadEmptySize;
    var trusted: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash("trusted", &trusted, .{});
    if (try bucket.downloadVerifiedFile(a, "explicit", dir, "explicit.bin", .{ .expected_sha256 = trusted }) != 7) return error.BadExplicitSize;
    if (bucket.downloadVerifiedFile(a, "corrupt", dir, "corrupt.bin", .{})) |_| return error.ExpectedChecksumMismatch else |err| if (err != error.ChecksumMismatch) return err;
    if (bucket.downloadVerifiedFile(a, "missing", dir, "missing.bin", .{})) |_| return error.MissingChecksumAccepted else |err| if (err != error.MissingChecksum) return err;
    if (bucket.downloadVerifiedFile(a, "composite", dir, "composite.bin", .{})) |_| return error.CompositeChecksumAccepted else |err| if (err != error.UnsupportedChecksumType) return err;
    if (bucket.downloadVerifiedFile(a, "malformed", dir, "malformed.bin", .{})) |_| return error.MalformedChecksumAccepted else |err| if (err != error.InvalidChecksum) return err;
    if (bucket.downloadVerifiedFile(a, "partial", dir, "partial.bin", .{})) |_| return error.PartialDownloadAccepted else |err| if (err != error.UnexpectedEndOfStream) return err;
    if (bucket.downloadVerifiedFile(a, "large", dir, "limited.bin", .{ .max_bytes = 1024 })) |_| return error.SizeLimitMissed else |err| if (err != error.StreamTooLong) return err;
    try dir.writeFile(io, .{ .sub_path = "existing.bin", .data = "preserve" });
    if (bucket.downloadVerifiedFile(a, "small", dir, "existing.bin", .{})) |_| return error.ExistingDestinationOverwritten else |err| if (err != error.PathAlreadyExists) return err;
    const existing = try dir.readFileAlloc(io, "existing.bin", a, .limited(128));
    if (!std.mem.eql(u8, existing, "preserve")) return error.ExistingDestinationChanged;
    client.timeout_policy.attempt_ms = 100;
    if (bucket.downloadVerifiedFile(a, "slow", dir, "slow.bin", .{})) |_| return error.TimeoutMissed else |err| if (err != error.AwsTimeout) return err;
    client.timeout_policy.attempt_ms = 5_000;
    var state: CanceledDownload = .{};
    var group: Io.Group = .init;
    try group.concurrent(io, CanceledDownload.run, .{ bucket, a, dir, &state });
    try io.sleep(.fromMilliseconds(200), .awake);
    group.cancel(io);
    if (!state.canceled.load(.acquire)) return error.CancellationNotPropagated;
}
