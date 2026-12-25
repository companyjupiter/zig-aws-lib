//! Part limits, the completion document and response parsing for multipart uploads.
const std = @import("std");
const xml = @import("../../protocol/query.zig");
const S = []const u8;
const A = std.mem.Allocator;

// https://docs.aws.amazon.com/AmazonS3/latest/userguide/qfacts.html
const min_part = 5 * 1024 * 1024;
const max_part = 5 * 1024 * 1024 * 1024;
const max_parts = 10_000;

/// An uploaded part. Keep every part and pass them all, in order, to completeMultipartUpload.
pub const Part = struct { number: u16, size: u64, etag: S, sha256: [32]u8 };
pub const CompletedUpload = struct { etag: S };

pub fn checkNumber(number: u16) !void {
    if (number == 0 or number > max_parts) return error.InvalidPartNumber;
}

/// Any part can be the last one, so only its upper bound is known when it is sent.
pub fn checkSize(size: u64) !void {
    if (size > max_part) return error.InvalidPartSize;
}

/// Parts needed for a file. An empty file is one empty part.
pub fn count(size: u64, part_size: u64) !usize {
    if (part_size < min_part or part_size > max_part) return error.InvalidPartSize;
    const parts = @max(1, std.math.divCeil(u64, size, part_size) catch unreachable);
    if (parts > max_parts) return error.InvalidPartCount;
    return @intCast(parts);
}

/// S3 requires consecutive numbers from 1 when parts carry checksums.
pub fn completion(a: A, parts: []const Part) !S {
    if (parts.len == 0 or parts.len > max_parts) return error.InvalidPartCount;
    var body = std.Io.Writer.Allocating.init(a);
    const w = &body.writer;
    try w.writeAll("<CompleteMultipartUpload xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\">");
    for (parts, 1..) |part, number| {
        if (part.number != number) return error.InvalidPartOrder;
        try checkSize(part.size);
        if (number < parts.len and part.size < min_part) return error.InvalidPartSize;
        try w.print("<Part><ChecksumSHA256>{b64}</ChecksumSHA256><ETag>", .{&part.sha256});
        for (part.etag) |ch| switch (ch) {
            '&' => try w.writeAll("&amp;"),
            '<' => try w.writeAll("&lt;"),
            '>' => try w.writeAll("&gt;"),
            else => try w.writeByte(ch),
        };
        try w.print("</ETag><PartNumber>{d}</PartNumber></Part>", .{number});
    }
    try w.writeAll("</CompleteMultipartUpload>");
    return body.written();
}

pub fn parseUploadId(a: A, body: S) !S {
    return xml.required(a, try xml.root(a, body, "InitiateMultipartUploadResult"), "UploadId");
}

pub fn parseCompleted(a: A, body: S) !CompletedUpload {
    return .{ .etag = try xml.required(a, try xml.root(a, body, "CompleteMultipartUploadResult"), "ETag") };
}

test "S3 multipart sizes and counts stop at the documented limits" {
    const testing = std.testing;
    try testing.expectEqual(1, try count(0, min_part));
    try testing.expectEqual(1, try count(min_part, min_part));
    try testing.expectEqual(2, try count(min_part + 1, min_part));
    try testing.expectEqual(max_parts, try count(max_parts * min_part, min_part));
    try testing.expectError(error.InvalidPartCount, count(max_parts * min_part + 1, min_part));
    try testing.expectEqual(max_parts, try count(max_parts * max_part, max_part));
    try testing.expectError(error.InvalidPartCount, count(std.math.maxInt(u64), max_part));
    try testing.expectError(error.InvalidPartSize, count(1, min_part - 1));
    try testing.expectError(error.InvalidPartSize, count(1, max_part + 1));
}

test "S3 multipart part numbers and sizes are checked one at a time" {
    try checkNumber(1);
    try checkNumber(max_parts);
    try std.testing.expectError(error.InvalidPartNumber, checkNumber(0));
    try std.testing.expectError(error.InvalidPartNumber, checkNumber(max_parts + 1));
    try checkSize(0);
    try checkSize(max_part);
    try std.testing.expectError(error.InvalidPartSize, checkSize(max_part + 1));
}

test "S3 multipart completion lists ordered parts with checksums" {
    const testing = std.testing;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const first: Part = .{ .number = 1, .size = min_part, .etag = "\"a&b\"", .sha256 = @splat(0) };
    const last: Part = .{ .number = 2, .size = 1, .etag = "\"c\"", .sha256 = @splat(0) };
    const sum = "<ChecksumSHA256>AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=</ChecksumSHA256>";
    try testing.expectEqualStrings("<CompleteMultipartUpload xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\">" ++
        "<Part>" ++ sum ++ "<ETag>\"a&amp;b\"</ETag><PartNumber>1</PartNumber></Part>" ++
        "<Part>" ++ sum ++ "<ETag>\"c\"</ETag><PartNumber>2</PartNumber></Part></CompleteMultipartUpload>", try completion(a, &.{ first, last }));
    try testing.expectError(error.InvalidPartOrder, completion(a, &.{ last, first }));
    try testing.expectError(error.InvalidPartOrder, completion(a, &.{last}));
    try testing.expectError(error.InvalidPartCount, completion(a, &.{}));
    try testing.expectError(error.InvalidPartCount, completion(a, &@as([max_parts + 1]Part, @splat(first))));
    var short = first;
    short.size = min_part - 1;
    _ = try completion(a, &.{short});
    try testing.expectError(error.InvalidPartSize, completion(a, &.{ short, last }));
}

test "S3 multipart responses need an upload ID and a final ETag" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("id+/=", try parseUploadId(a, "<InitiateMultipartUploadResult><UploadId>id+/=</UploadId></InitiateMultipartUploadResult>"));
    try std.testing.expectError(error.MissingField, parseUploadId(a, "<InitiateMultipartUploadResult><UploadId/></InitiateMultipartUploadResult>"));
    const done = try parseCompleted(a, "  \n<?xml version=\"1.0\"?>\n <CompleteMultipartUploadResult><ETag>&quot;x-2&quot;</ETag></CompleteMultipartUploadResult>");
    try std.testing.expectEqualStrings("\"x-2\"", done.etag);
    try std.testing.expectError(error.InvalidResponse, parseCompleted(a, "<Error><Code>InternalError</Code></Error>"));
}
