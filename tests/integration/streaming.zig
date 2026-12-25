//! Local HTTP streaming and response-limit checks.
const std = @import("std");
const aws = @import("aws");
const limit = 8 * 1024 * 1024;

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var buffered = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer buffered.deinit();
    buffered.test_port = @import("transport").port;
    buffered.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    const host = "s3.us-east-1.amazonaws.com";
    const bucket = try aws.s3.Bucket.init(&buffered, a, "examplebucket");
    try std.testing.expectError(error.InvalidRange, bucket.getObjectRange(a, "invalid", 2, 0));
    try std.testing.expectError(error.InvalidRange, bucket.getObjectRange(a, "overflow", std.math.maxInt(u64), 2));
    const part = try bucket.getObjectRange(a, "range", 2, 3);
    if (part.first != 2 or part.last != 4 or part.total != 20 or !std.mem.eql(u8, part.body, "cde")) return error.BadRange;
    const tail = try bucket.getObjectRange(a, "range-eof", 2, 3);
    if (tail.first != 2 or tail.last != 3 or tail.total != 4 or !std.mem.eql(u8, tail.body, "cd")) return error.BadRangeEnd;
    for ([_][]const u8{ "range-other", "range-missing", "range-duplicate", "range-overflow", "range-short", "range-total", "range-malformed", "range-mismatch" }) |key| {
        if (bucket.getObjectRange(a, key, 2, 3)) |_| return error.BadRangeAccepted else |err| if (err != error.InvalidContentRange) return err;
    }
    try std.testing.expectError(error.RangeNotHonored, bucket.getObjectRange(a, "range-ignored", 2, 3));
    try std.testing.expectError(error.StreamTooLong, bucket.getObjectRange(a, "range-over", 2, 3));
    try std.testing.expectError(error.Aws, bucket.getObject(a, "full-request"));
    const exact = try buffered.request(a, .GetObject, .{ .host = host, .path = "/exact" });
    if (exact.body.len != limit) return error.WrongBufferedLength;
    if (buffered.request(a, .GetObject, .{ .host = host, .path = "/over" })) |_| return error.LimitMissed else |err| if (err != error.StreamTooLong) return err;
    if (buffered.request(a, .GetObject, .{ .host = host, .path = "/truncated-buffered" })) |_| return error.BufferedTruncationMissed else |err| if (err != error.UnexpectedEndOfStream) return err;

    const memory = try init.gpa.alloc(u8, 1024 * 1024);
    defer init.gpa.free(memory);
    var fixed = std.heap.FixedBufferAllocator.init(memory);
    var client = try aws.Client.init(fixed.allocator(), init.io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    client.timeout_policy.attempt_ms = 5_000;
    var count: std.Io.Writer.Discarding = .init(&.{});
    const streamed = try client.request(a, .GetObject, .{ .host = host, .path = "/stream", .response_writer = &count.writer });
    if (streamed.body.len != 0 or count.fullCount() != limit) return error.BadStreamingLength;
    count = .init(&.{});
    _ = try client.request(a, .GetObject, .{ .host = host, .path = "/custom", .response_writer = &count.writer, .response_limit = limit + 1 });
    if (count.fullCount() != limit + 1) return error.BadCustomLimit;
    var output_buffer: [32]u8 = undefined;
    var writer: std.Io.Writer = .fixed(&output_buffer);
    _ = try client.request(a, .GetObject, .{ .host = host, .path = "/chunks", .response_writer = &writer, .response_limit = 9 });
    if (!std.mem.eql(u8, writer.buffered(), "AAABBBCCC")) return error.BadChunks;
    count = .init(&.{});
    if (client.request(a, .GetObject, .{ .host = host, .path = "/stream-over", .response_writer = &count.writer })) |_| return error.StreamLimitMissed else |err| if (err != error.StreamTooLong) return err;
    if (count.fullCount() != limit) return error.BadStreamLimit;
    count = .init(&.{});
    if (client.request(a, .GetObject, .{ .host = host, .path = "/truncated", .response_writer = &count.writer })) |_| return error.TruncationMissed else |_| {}
    if (count.fullCount() == 0 or count.fullCount() > 9000) return error.BadTruncation;
    count = .init(&.{});
    if (client.request(a, .GetObject, .{ .host = host, .path = "/chunk-truncated", .response_writer = &count.writer })) |_| return error.ChunkTruncationMissed else |_| {}
    if (count.fullCount() != 8192) return error.BadChunkTruncation;
    count = .init(&.{});
    client.timeout_policy.attempt_ms = 100;
    if (client.request(a, .GetObject, .{ .host = host, .path = "/stalled", .response_writer = &count.writer })) |_| return error.TimeoutMissed else |err| if (err != error.AwsTimeout) return err;
    if (count.fullCount() != 8192) return error.StreamReplay;
    client.timeout_policy.attempt_ms = 5_000;
    var small: [10]u8 = undefined;
    writer = .fixed(&small);
    if (client.request(a, .GetObject, .{ .host = host, .path = "/writer-fail", .response_writer = &writer })) |_| return error.WriterFailureMissed else |err| if (err != error.WriteFailed) return err;
    count = .init(&.{});
    client.retry_policy.max_attempts = 1;
    if (client.request(a, .GetObject, .{ .host = host, .path = "/error-small", .response_writer = &count.writer })) |_| return error.AwsErrorMissed else |err| if (err != error.Aws) return err;
    if (count.fullCount() != 0) return error.ErrorBodyStreamed;
    if (client.request(a, .GetObject, .{ .host = host, .path = "/error", .response_writer = &count.writer, .error_limit = 4 })) |_| return error.ErrorLimitMissed else |err| if (err != error.StreamTooLong) return err;
    if (count.fullCount() != 0) return error.ErrorBodyStreamed;
}
