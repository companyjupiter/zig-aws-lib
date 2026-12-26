//! Regional S3 general-purpose buckets. Upload bytes or stream an already-hashed, open file.
const std = @import("std");
const inventory = @import("inventory.zig");
const multipart = @import("multipart.zig");
const parallel = @import("parallel.zig");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const Part = multipart.Part;
const CompletedUpload = multipart.CompletedUpload;
const S = []const u8;
const Allocator = std.mem.Allocator;
const fmt = std.fmt.allocPrint;
const eq = std.mem.eql;
fn verifyContents(expected: S, actual: S) !void {
    if (!eq(u8, expected, actual)) return error.ObjectMismatch;
}
pub const Object = struct { key: S, size: u64 };
/// The checksum S3 stores for an object, and whether it covers the whole object or its parts.
pub const ObjectInfo = struct { checksum: ?S, kind: ?S };
pub const Encryption = union(enum) {
    bucket_default,
    aes256,
    kms: ?S,

    fn add(e: Encryption, a: Allocator, headers: *std.ArrayList(std.http.Header)) !void {
        const algorithm: S = switch (e) {
            .bucket_default => return,
            .aes256 => "AES256",
            .kms => "aws:kms",
        };
        try headers.append(a, .{ .name = "x-amz-server-side-encryption", .value = algorithm });
        if (e == .kms) if (e.kms) |id| {
            if (id.len == 0) return error.InvalidKeyId;
            try headers.append(a, .{ .name = "x-amz-server-side-encryption-aws-kms-key-id", .value = id });
        };
    }
};
pub const Bucket = struct {
    client: *api.Client,
    host: S,
    root: S,

    pub fn init(c: *api.Client, a: Allocator, name: S) !Bucket {
        if (name.len < 3 or name.len > 63 or !std.ascii.isAlphanumeric(name[0]) or !std.ascii.isAlphanumeric(name[name.len - 1]) or std.mem.indexOf(u8, name, "..") != null)
            return error.InvalidBucket;
        for (name) |ch| if (!std.ascii.isLower(ch) and !std.ascii.isDigit(ch) and ch != '-' and ch != '.') return error.InvalidBucket;
        if (c.endpointFor("S3")) |url| return .{ .client = c, .host = try api.Client.endpointHost(url), .root = try fmt(a, "/{s}/", .{name}) };
        // Dotted names do not match a single-label wildcard certificate.
        const dotted = std.mem.indexOfScalar(u8, name, '.') != null;
        return .{
            .client = c,
            .host = if (dotted) try fmt(a, "s3.{s}.amazonaws.com", .{c.region}) else try fmt(a, "{s}.s3.{s}.amazonaws.com", .{ name, c.region }),
            .root = if (dotted) try fmt(a, "/{s}/", .{name}) else "/",
        };
    }
    pub fn getBucketLocation(b: Bucket, a: Allocator) !S {
        const reply = try b.client.request(a, .GetBucketLocation, .{ .host = b.host, .path = b.root, .query = "location=" });
        return inventory.parseLocation(a, reply.body);
    }
    pub fn getBucketVersioning(b: Bucket, a: Allocator) !inventory.Versioning {
        const reply = try b.client.request(a, .GetBucketVersioning, .{ .host = b.host, .path = b.root, .query = "versioning=" });
        return inventory.parseVersioning(a, reply.body);
    }
    /// A bucket without a tag set returns an empty slice.
    pub fn getBucketTagging(b: Bucket, a: Allocator) ![]const inventory.Tag {
        const reply = b.client.request(a, .GetBucketTagging, .{ .host = b.host, .path = b.root, .query = "tagging=" }) catch |err| {
            if (err == error.Aws and eq(u8, b.client.last_error, "NoSuchTagSet")) return &.{};
            return err;
        };
        return inventory.parseTags(a, reply.body);
    }
    pub fn getObjectTagging(b: Bucket, a: Allocator, key: S) ![]const inventory.Tag {
        const reply = try b.client.request(a, .GetObjectTagging, .{ .host = b.host, .path = try b.path(a, key), .query = "tagging=" });
        return inventory.parseTags(a, reply.body);
    }
    fn path(b: Bucket, a: Allocator, key: S) !S {
        if (key.len == 0 or key.len > 1024) return error.InvalidKey;
        return std.mem.concat(a, u8, &.{ b.root, try sig.escape(a, key, true) });
    }
    /// In-memory reads share the transport's 8 MiB limit. For larger objects use a download URL.
    /// Read into the caller's arena and compare every byte with the expected payload.
    pub fn getVerifiedObject(b: Bucket, a: Allocator, key: S, expected: S) !S {
        const actual = try b.getObject(a, key);
        try verifyContents(expected, actual);
        return actual;
    }

    pub fn getObject(b: Bucket, a: Allocator, key: S) !S {
        return (try b.client.request(a, .GetObject, .{ .host = b.host, .path = try b.path(a, key) })).body;
    }

    pub const ObjectRange = struct { body: S, first: u64, last: u64, total: u64 };

    /// Read at most length bytes starting at first. S3 may clip the end at EOF.
    /// The caller can use total to reject objects larger than its policy allows.
    pub fn getObjectRange(b: Bucket, a: Allocator, key: S, first: u64, length: usize) !ObjectRange {
        if (length == 0) return error.InvalidRange;
        const last = std.math.add(u64, first, length - 1) catch return error.InvalidRange;
        const value = try fmt(a, "bytes={d}-{d}", .{ first, last });
        const reply = try b.client.request(a, .GetObject, .{
            .host = b.host,
            .path = try b.path(a, key),
            .extra = &.{.{ .name = "range", .value = value }},
            .response_limit = length,
        });
        const r = reply.content_range orelse return error.InvalidContentRange;
        if (r.first != first or r.last != @min(last, r.total - 1) or
            reply.body.len != r.last - r.first + 1) return error.InvalidContentRange;
        return .{ .body = reply.body, .first = r.first, .last = r.last, .total = r.total };
    }

    /// Streams at most limit bytes to the caller-owned writer and flushes it.
    pub fn getObjectToWriter(b: Bucket, a: Allocator, key: S, writer: *std.Io.Writer, limit: usize) !void {
        _ = try b.client.request(a, .GetObject, .{
            .host = b.host,
            .path = try b.path(a, key),
            .response_writer = writer,
            .response_limit = limit,
        });
    }

    pub const DownloadFileOptions = struct {
        max_bytes: usize = std.math.maxInt(usize),
        /// Trusted full-object SHA-256. Null requires S3's full-object SHA-256 header.
        expected_sha256: ?[32]u8 = null,
    };

    /// Downloads into a temporary file and atomically links it only after verification.
    /// Existing destinations are never replaced. `dir`, `destination`, and `key`
    /// remain caller-owned and must stay valid until the call finishes.
    pub fn downloadVerifiedFile(b: Bucket, a: Allocator, key: S, dir: std.Io.Dir, destination: S, options: DownloadFileOptions) !u64 {
        const io = b.client.http.io;
        var temporary = try dir.createFileAtomic(io, destination, .{});
        defer {
            const previous = io.swapCancelProtection(.blocked);
            temporary.deinit(io);
            _ = io.swapCancelProtection(previous);
        }
        var file_buffer: [8192]u8 = undefined;
        var file_writer = temporary.file.writerStreaming(io, &file_buffer);
        var hash_buffer: [8192]u8 = undefined;
        var hashing = std.Io.Writer.hashed(&file_writer.interface, std.crypto.hash.sha2.Sha256.init(.{}), &hash_buffer);
        const reply = b.client.request(a, .GetObject, .{
            .host = b.host,
            .path = try b.path(a, key),
            .extra = &.{.{ .name = "x-amz-checksum-mode", .value = "ENABLED" }},
            .response_writer = &hashing.writer,
            .response_limit = options.max_bytes,
        }) catch |err| {
            if (err == error.WriteFailed) return file_writer.err orelse err;
            return err;
        };
        file_writer.interface.flush() catch |err| return file_writer.err orelse err;
        var actual: [32]u8 = undefined;
        hashing.hasher.final(&actual);
        try verifySha256(actual, options.expected_sha256, reply.checksum, reply.checksum_type);
        const bytes = (try temporary.file.stat(io)).size;
        try temporary.file.sync(io);
        try temporary.link(io);
        return bytes;
    }

    pub const ParallelDownloadOptions = struct {
        /// Bytes per request, at least 1.
        range_size: u64 = 8 * 1024 * 1024,
        /// Ranges requested at once, at least 1. Memory use does not depend on `range_size`. With more
        /// than 1, the client's allocator and retry hooks must be safe to use from several tasks.
        parallel: usize = 4,
        max_bytes: u64 = std.math.maxInt(u64),
        /// Trusted SHA-256 of the whole object. The file is read again to check it.
        expected_sha256: ?[32]u8 = null,
    };

    /// Downloads byte ranges in parallel into a temporary file, and links it only when it is complete.
    /// Every range must come from the object version seen first, or the call fails with
    /// error.ObjectChanged. Contents are checked only against `expected_sha256`, not against checksums
    /// stored in S3. Existing destinations are never replaced. Returns the size.
    pub fn downloadFile(b: Bucket, a: Allocator, key: S, dir: std.Io.Dir, destination: S, options: ParallelDownloadOptions) !u64 {
        const io = b.client.http.io;
        if (options.range_size == 0) return error.InvalidRange;
        const limit = try parallel.width(options.parallel, std.math.maxInt(usize));
        const head = try b.client.request(a, .HeadObject, .{ .host = b.host, .path = try b.path(a, key) });
        const size = head.content_length orelse return error.MissingContentLength;
        const etag = head.etag orelse return error.MissingETag;
        if (size > options.max_bytes) return error.StreamTooLong;
        const count = std.math.cast(usize, std.math.divCeil(u64, size, options.range_size) catch unreachable) orelse return error.InvalidRange;
        const tasks = @min(limit, count);
        const gpa = b.client.http.allocator;
        const buffer = try gpa.alloc(u8, std.math.mul(usize, tasks, 64 * 1024) catch return error.OutOfMemory);
        defer gpa.free(buffer);

        var temporary = try dir.createFileAtomic(io, destination, .{});
        defer {
            const previous = io.swapCancelProtection(.blocked);
            temporary.deinit(io);
            _ = io.swapCancelProtection(previous);
        }
        const job: RangeJob = .{ .bucket = b, .key = key, .etag = etag, .size = size, .range_size = options.range_size, .file = temporary.file };
        try parallel.run(b.client, count, tasks, buffer, job);
        if (options.expected_sha256) |expected| try verifySha256(try hashTemporary(&temporary, io), expected, null, null);
        try temporary.file.sync(io);
        try temporary.link(io);
        return size;
    }

    /// Tasks share this value. Each one writes only its own range of the file.
    const RangeJob = struct {
        bucket: Bucket,
        key: S,
        etag: S,
        size: u64,
        range_size: u64,
        file: std.Io.File,

        pub fn piece(job: RangeJob, client: *api.Client, scratch: Allocator, buffer: []u8, index: usize) !void {
            var attempt: usize = 1;
            while (true) : (attempt += 1) {
                var out = job.file.writer(client.http.io, buffer);
                const range = rangeAt(job.size, job.range_size, index);
                out.pos = range.first;
                job.fetch(client, scratch, range, &out) catch |err| {
                    if (err == error.WriteFailed) return out.err orelse err;
                    // The client does not repeat a request once output begins. Here it can start over,
                    // because the range is written to the same place again.
                    const started = err == error.UnexpectedEndOfStream or out.logicalPos() != range.first;
                    if (!started or !interrupted(err) or attempt >= client.retry_policy.max_attempts) return err;
                    continue;
                };
                return;
            }
        }

        fn fetch(job: RangeJob, client: *api.Client, a: Allocator, range: Range, out: *std.Io.File.Writer) !void {
            const b: Bucket = .{ .client = client, .host = job.bucket.host, .root = job.bucket.root };
            const reply = client.request(a, .GetObject, .{
                .host = b.host,
                .path = try b.path(a, job.key),
                .extra = &.{
                    .{ .name = "range", .value = try fmt(a, "bytes={d}-{d}", .{ range.first, range.last }) },
                    .{ .name = "if-match", .value = job.etag },
                },
                .response_writer = &out.interface,
                .response_limit = std.math.cast(usize, range.last - range.first + 1) orelse return error.InvalidRange,
            }) catch |err| {
                if (err == error.Aws) if (client.last_aws_error) |detail| if (detail.status == 412) return error.ObjectChanged;
                return err;
            };
            const r = reply.content_range orelse return error.InvalidContentRange;
            if (r.total != job.size or !eq(u8, reply.etag orelse job.etag, job.etag)) return error.ObjectChanged;
            if (r.first != range.first or r.last != range.last or out.pos != range.last + 1) return error.InvalidContentRange;
        }
    };

    pub const Download = struct { expires_s: u32, version_id: ?S = null };
    pub const Upload = struct {
        expires_s: u32,
        size: u64,
        content_type: S,
        sha256: [32]u8,
        encryption: Encryption = .bucket_default,
    };
    pub const SignedUpload = struct { url: S, headers: []const std.http.Header };

    pub fn presignDownload(b: Bucket, a: Allocator, key: S, options: Download) !S {
        const now = std.Io.Timestamp.now(b.client.http.io, .real).toSeconds();
        var headers = [_]std.http.Header{.{ .name = "host", .value = b.host }};
        return b.presign(a, .GET, key, now, options.expires_s, options.version_id, &headers);
    }

    /// Send the returned headers unchanged. Content length, digest and write-once
    /// semantics must travel with the URL and are bound by the same signature.
    pub fn presignUpload(b: Bucket, a: Allocator, key: S, options: Upload) !SignedUpload {
        const now = std.Io.Timestamp.now(b.client.http.io, .real).toSeconds();
        const checksum = try a.alloc(u8, 44);
        var headers: std.ArrayList(std.http.Header) = .empty;
        try headers.appendSlice(a, &.{
            .{ .name = "content-length", .value = try fmt(a, "{d}", .{options.size}) },
            .{ .name = "content-type", .value = options.content_type },
            .{ .name = "host", .value = b.host },
            .{ .name = "if-none-match", .value = "*" },
            .{ .name = "x-amz-checksum-sha256", .value = std.base64.standard.Encoder.encode(checksum, &options.sha256) },
        });
        try options.encryption.add(a, &headers);
        return .{ .url = try b.presign(a, .PUT, key, now, options.expires_s, null, headers.items), .headers = headers.items };
    }

    fn presign(b: Bucket, a: Allocator, comptime method: std.http.Method, key: S, now: i64, ttl: u32, version: ?S, headers: []std.http.Header) !S {
        if (ttl == 0 or ttl > 604800) return error.InvalidExpiry;
        if (version) |v| if (v.len == 0 or v.len > 1024) return error.InvalidVersion;
        var segments = std.mem.splitScalar(u8, key, '/');
        while (segments.next()) |part| {
            if (eq(u8, part, ".") or eq(u8, part, "..")) return error.InvalidKey;
        }
        const target = try b.path(a, key);
        const block = try sig.canonicalHeaders(a, headers);
        const date = try sig.timestamp(now);
        const region = b.client.region;
        const owned = try b.client.resolveOwned(a, now);
        defer owned.release(a);
        const creds = owned.keys;
        try creds.validate();
        if (creds.expiration_unix != 0 and now + ttl > creds.expiration_unix) return error.InvalidExpiry;
        const scope = try fmt(a, "{s}/{s}/s3/aws4_request", .{ date[0..8], region });
        var query = std.Io.Writer.Allocating.init(a);
        try sig.writePresignFields(&query.writer, creds, scope, &date, ttl, block.names);
        if (version) |v| {
            try query.writer.writeAll("&versionId=");
            try sig.writeEncoded(&query.writer, v, false);
        }
        const request = try fmt(a, "{s}\n{s}\n{s}\n{s}\n{s}\nUNSIGNED-PAYLOAD", .{ @tagName(method), target, query.written(), block.fields, block.names });
        const message = try fmt(a, "AWS4-HMAC-SHA256\n{s}\n{s}\n{s}", .{ &date, scope, &sig.sha256(request) });
        const digest = try sig.signature(creds.secret, date[0..8], region, "s3", message);
        return fmt(a, "{s}{s}?{s}&X-Amz-Signature={s}", .{ try api.Client.origin(b.client.endpointFor("S3"), a, b.host), target, query.written(), &digest });
    }

    pub fn listObjectsV2(b: Bucket, a: Allocator, prefix: S) ![]const Object {
        var objects: std.ArrayList(Object) = .empty;
        var seen: std.StringHashMapUnmanaged(void) = .empty;
        const query = try fmt(a, "encoding-type=url&list-type=2&prefix={s}", .{try sig.escape(a, prefix, false)});
        var next: ?S = null;
        for (0..10000) |_| {
            var page = std.heap.ArenaAllocator.init(std.heap.page_allocator);
            defer page.deinit();
            const tmp = page.allocator();
            const target = if (next) |token| try fmt(tmp, "continuation-token={s}&{s}", .{ try sig.escape(tmp, token, false), query }) else query;
            const response = try b.client.request(tmp, .ListObjectsV2, .{ .host = b.host, .path = b.root, .query = target });
            const token = try parsePage(a, &objects, prefix, response.body) orelse return objects.items;
            if ((try seen.getOrPut(a, token)).found_existing) return error.InvalidNextToken;
            next = token;
        }
        return error.TooManyPages;
    }

    pub fn headObject(b: Bucket, a: Allocator, key: S) !ObjectInfo {
        const res = try b.client.request(a, .HeadObject, .{
            .host = b.host,
            .path = try b.path(a, key),
            .extra = &.{.{ .name = "x-amz-checksum-mode", .value = "ENABLED" }},
        });
        return .{ .checksum = res.checksum, .kind = res.checksum_type };
    }
    pub const PutOptions = struct {
        mtime: ?S = null,
        once: bool = false,
        encryption: Encryption = .bucket_default,
    };

    /// Borrow bytes for this call. The same digest signs and checks the payload.
    pub fn putBytes(b: Bucket, a: Allocator, key: S, bytes: S, options: PutOptions) !void {
        var digest: [32]u8 = undefined;
        std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
        const sha = std.fmt.bytesToHex(digest, .lower);
        return b.put(a, key, .{ .host = b.host, .body = bytes, .hash = &sha }, &digest, options);
    }

    pub fn putObject(b: Bucket, a: Allocator, key: S, file: std.Io.File, sha: S, options: PutOptions) !void {
        var digest: [32]u8 = undefined;
        if (sha.len != 64) return error.InvalidChecksum;
        _ = try std.fmt.hexToBytes(&digest, sha);
        return b.put(a, key, .{ .host = b.host, .file = file, .hash = sha }, &digest, options);
    }

    fn put(b: Bucket, a: Allocator, key: S, source: api.Input, digest: *const [32]u8, options: PutOptions) !void {
        var checksum: [44]u8 = undefined;
        var headers: std.ArrayList(std.http.Header) = .empty;
        try headers.append(a, .{ .name = "x-amz-checksum-sha256", .value = std.base64.standard.Encoder.encode(&checksum, digest) });
        if (options.once) try headers.append(a, .{ .name = "if-none-match", .value = "*" });
        try options.encryption.add(a, &headers);
        if (options.mtime) |date| try headers.append(a, .{ .name = "x-amz-meta-mtime", .value = date });
        var input = source;
        input.path = try b.path(a, key);
        input.extra = headers.items;
        _ = try b.client.request(a, .PutObject, input);
    }
    pub fn deleteObject(b: Bucket, a: Allocator, key: S) !void {
        _ = try b.client.request(a, .DeleteObject, .{ .host = b.host, .path = try b.path(a, key) });
    }

    pub const MultipartOptions = struct {
        mtime: ?S = null,
        encryption: Encryption = .bucket_default,
    };
    pub const CompleteOptions = struct {
        /// Fail if the key already exists. S3 checks this on completion, not when the upload starts.
        once: bool = false,
    };

    /// Start a multipart upload and return its ID. S3 bills for uploaded parts until the
    /// upload is completed or aborted.
    pub fn createMultipartUpload(b: Bucket, a: Allocator, key: S, options: MultipartOptions) !S {
        var headers: std.ArrayList(std.http.Header) = .empty;
        try headers.appendSlice(a, &.{
            .{ .name = "x-amz-checksum-algorithm", .value = "SHA256" },
            .{ .name = "x-amz-checksum-type", .value = "COMPOSITE" },
        });
        try options.encryption.add(a, &headers);
        if (options.mtime) |date| try headers.append(a, .{ .name = "x-amz-meta-mtime", .value = date });
        const reply = try b.client.request(a, .CreateMultipartUpload, .{ .host = b.host, .path = try b.path(a, key), .query = "uploads=", .extra = headers.items });
        return multipart.parseUploadId(a, reply.body);
    }

    /// Upload one part, numbered from 1 to 10,000, with its SHA-256. Every part except the last
    /// must be 5 MiB to 5 GiB. Retries resend only this part, and reusing a number replaces that part.
    pub fn uploadPart(b: Bucket, a: Allocator, key: S, upload_id: S, number: u16, bytes: S) !Part {
        try multipart.checkNumber(number);
        try multipart.checkSize(bytes.len);
        var digest: [32]u8 = undefined;
        std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
        const sha = std.fmt.bytesToHex(digest, .lower);
        var checksum: [44]u8 = undefined;
        const reply = try b.client.request(a, .UploadPart, .{
            .host = b.host,
            .path = try b.path(a, key),
            .query = try fmt(a, "partNumber={d}&{s}", .{ number, try uploadQuery(a, upload_id) }),
            .body = bytes,
            .hash = &sha,
            .extra = &.{.{ .name = "x-amz-checksum-sha256", .value = std.base64.standard.Encoder.encode(&checksum, &digest) }},
        });
        return .{ .number = number, .size = bytes.len, .etag = reply.etag orelse return error.MissingETag, .sha256 = digest };
    }

    /// Assemble the object from every part, numbered consecutively from 1. A failure that S3
    /// reports inside an HTTP 200 response is returned as error.Aws, with status 500 in the details.
    pub fn completeMultipartUpload(b: Bucket, a: Allocator, key: S, upload_id: S, parts: []const Part, options: CompleteOptions) !CompletedUpload {
        const once = [_]std.http.Header{.{ .name = "if-none-match", .value = "*" }};
        const reply = try b.client.request(a, .CompleteMultipartUpload, .{
            .host = b.host,
            .path = try b.path(a, key),
            .query = try uploadQuery(a, upload_id),
            .body = try multipart.completion(a, parts),
            .extra = if (options.once) &once else &.{},
        });
        return multipart.parseCompleted(a, reply.body);
    }

    /// Delete the parts of an unfinished upload. Wait for its uploadPart calls to finish first.
    pub fn abortMultipartUpload(b: Bucket, a: Allocator, key: S, upload_id: S) !void {
        _ = try b.client.request(a, .AbortMultipartUpload, .{ .host = b.host, .path = try b.path(a, key), .query = try uploadQuery(a, upload_id) });
    }

    pub const UploadFileOptions = struct {
        /// 5 MiB to 5 GiB. S3 allows at most 10,000 parts.
        part_size: u64 = 8 * 1024 * 1024,
        /// Parts sent at once, at least 1. Each one holds `part_size` bytes in memory. With more
        /// than 1, the client's allocator and retry hooks must be safe to use from several tasks.
        parallel: usize = 4,
        mtime: ?S = null,
        once: bool = false,
        encryption: Encryption = .bucket_default,
        /// Receives the upload ID if a failed upload could not be aborted, and null otherwise.
        /// Pass the ID to abortMultipartUpload to stop S3 billing for its parts.
        leftover_upload_id: ?*?S = null,
    };

    /// Upload an open file in parts, several at a time. Leave the file unchanged until the call returns.
    /// On failure or cancellation the parts in progress end first, then the upload is aborted and the
    /// original error is returned.
    pub fn uploadFile(b: Bucket, a: Allocator, key: S, file: std.Io.File, options: UploadFileOptions) !CompletedUpload {
        if (options.leftover_upload_id) |out| out.* = null;
        const size = (try file.stat(b.client.http.io)).size;
        const count = try multipart.count(size, options.part_size);
        const tasks = try parallel.width(options.parallel, count);
        const gpa = b.client.http.allocator;
        const length = std.math.cast(usize, @min(size, options.part_size)) orelse return error.InvalidPartSize;
        // Outside the arena, which would reserve half as much again.
        const buffer = try gpa.alloc(u8, std.math.mul(usize, length, tasks) catch return error.OutOfMemory);
        defer gpa.free(buffer);
        var arena = std.heap.ArenaAllocator.init(gpa);
        defer arena.deinit();
        const tmp = arena.allocator();
        const parts = try tmp.alloc(Part, count);
        const id = try b.createMultipartUpload(a, key, .{ .mtime = options.mtime, .encryption = options.encryption });
        const job: PartJob = .{ .bucket = b, .a = tmp, .key = key, .id = id, .file = file, .size = size, .parts = parts };
        const done = job.send(tasks, buffer, options.once) catch |err| {
            if (!b.discard(key, id)) if (options.leftover_upload_id) |out| {
                out.* = id;
            };
            return err;
        };
        return .{ .etag = try a.dupe(u8, done.etag) };
    }

    /// Tasks share this value. Each one writes only its own elements of `parts`.
    const PartJob = struct {
        bucket: Bucket,
        /// Keeps the ETags until the upload completes.
        a: Allocator,
        key: S,
        id: S,
        file: std.Io.File,
        size: u64,
        parts: []Part,

        fn send(job: PartJob, tasks: usize, buffer: []u8, once: bool) !CompletedUpload {
            const b = job.bucket;
            try parallel.run(b.client, job.parts.len, tasks, buffer, job);
            if ((try job.file.stat(b.client.http.io)).size != job.size) return error.FileChanged;
            return b.completeMultipartUpload(job.a, job.key, job.id, job.parts, .{ .once = once });
        }

        pub fn piece(job: PartJob, client: *api.Client, scratch: Allocator, buffer: []u8, index: usize) !void {
            const b: Bucket = .{ .client = client, .host = job.bucket.host, .root = job.bucket.root };
            const offset = @as(u64, index) * buffer.len;
            const bytes = buffer[0..@intCast(@min(job.size - offset, buffer.len))];
            if (try job.file.readPositionalAll(client.http.io, bytes, offset) != bytes.len) return error.FileChanged;
            const part = &job.parts[index];
            part.* = try b.uploadPart(scratch, job.key, job.id, @intCast(index + 1), bytes);
            part.etag = try job.a.dupe(u8, part.etag);
        }
    };

    /// Abort after a failure, even when the task is canceled, and keep the AWS details of that failure.
    fn discard(b: Bucket, key: S, id: S) bool {
        const c = b.client;
        const previous = c.http.io.swapCancelProtection(.blocked);
        defer _ = c.http.io.swapCancelProtection(previous);
        const arena, const detail, const code = .{ c.error_arena, c.last_aws_error, c.last_error };
        c.error_arena = null;
        defer {
            if (c.error_arena) |*own| own.deinit();
            c.error_arena = arena;
            c.last_aws_error = detail;
            c.last_error = code;
        }
        var scratch = std.heap.ArenaAllocator.init(c.http.allocator);
        defer scratch.deinit();
        b.abortMultipartUpload(scratch.allocator(), key, id) catch |err| {
            const reason = c.last_aws_error orelse return false;
            // S3 no longer has the upload, so no parts remain.
            return err == error.Aws and eq(u8, reason.code, "NoSuchUpload");
        };
        return true;
    }
};

const Range = struct { first: u64, last: u64 };

fn rangeAt(size: u64, range_size: u64, index: usize) Range {
    const first = range_size * index;
    return .{ .first = first, .last = first + @min(size - first, range_size) - 1 };
}

/// The response stopped partway through its body.
fn interrupted(err: anyerror) bool {
    return switch (err) {
        error.UnexpectedEndOfStream, error.EndOfStream, error.ReadFailed, error.ConnectionResetByPeer, error.AwsTimeout => true,
        else => false,
    };
}

/// Reads the file back from disk. A named temporary file is open for writing only.
fn hashTemporary(temporary: *std.Io.File.Atomic, io: std.Io) ![32]u8 {
    const named = temporary.file_exists;
    const file = if (named) try temporary.dir.openFile(io, &std.fmt.hex(temporary.file_basename_hex), .{}) else temporary.file;
    defer if (named) file.close(io);
    var hasher = std.crypto.hash.sha2.Sha256.init(.{});
    var buffer: [64 * 1024]u8 = undefined;
    var offset: u64 = 0;
    while (true) {
        const n = try file.readPositionalAll(io, &buffer, offset);
        hasher.update(buffer[0..n]);
        offset += n;
        if (n < buffer.len) return hasher.finalResult();
    }
}

fn uploadQuery(a: Allocator, id: S) !S {
    if (id.len == 0) return error.InvalidUploadId;
    return fmt(a, "uploadId={s}", .{try sig.escape(a, id, false)});
}

fn verifySha256(actual: [32]u8, explicit: ?[32]u8, encoded: ?S, kind: ?S) !void {
    var expected: [32]u8 = undefined;
    if (explicit) |value| {
        expected = value;
    } else {
        if (kind) |value| if (!eq(u8, value, "FULL_OBJECT")) return error.UnsupportedChecksumType;
        const checksum = encoded orelse return error.MissingChecksum;
        const decoder = std.base64.standard.Decoder;
        if ((decoder.calcSizeForSlice(checksum) catch return error.InvalidChecksum) != expected.len) return error.InvalidChecksum;
        decoder.decode(&expected, checksum) catch return error.InvalidChecksum;
    }
    if (!eq(u8, &actual, &expected)) return error.ChecksumMismatch;
}

// Only the ListObjectsV2 subset. Encoded keys cannot contain XML markup.
// A partial or contradictory listing must never drive a deletion.
fn tag(xml: S, comptime name: S) !S {
    const start = "<" ++ name ++ ">";
    const end = "</" ++ name ++ ">";
    const pos = std.mem.indexOf(u8, xml, start) orelse return error.InvalidList;
    const rest = xml[pos + start.len ..];
    const n = std.mem.indexOf(u8, rest, end) orelse return error.InvalidList;
    if (std.mem.indexOfScalar(u8, rest[0..n], '<') != null or std.mem.indexOf(u8, rest[n..], start) != null) return error.InvalidList;
    return rest[0..n];
}

fn parsePage(a: Allocator, objects: *std.ArrayList(Object), prefix: S, body: S) !?S {
    var xml = std.mem.trim(u8, body, " \n\r\t");
    if (std.mem.startsWith(u8, xml, "<?xml ")) {
        const end = std.mem.indexOf(u8, xml, "?>") orelse return error.InvalidList;
        xml = std.mem.trimStart(u8, xml[end + 2 ..], " \n\r\t");
    }
    if (!(std.mem.startsWith(u8, xml, "<ListBucketResult ") or std.mem.startsWith(u8, xml, "<ListBucketResult>")) or
        !std.mem.endsWith(u8, xml, "</ListBucketResult>") or !eq(u8, try tag(xml, "EncodingType"), "url")) return error.InvalidList;
    const count = try std.fmt.parseInt(usize, try tag(xml, "KeyCount"), 10);
    const before = objects.items.len;
    var entries = std.mem.splitSequence(u8, xml, "<Contents>");
    _ = entries.first();
    while (entries.next()) |part| {
        const item = part[0 .. std.mem.indexOf(u8, part, "</Contents>") orelse return error.InvalidList];
        const raw = try tag(item, "Key");
        for (raw, 0..) |ch, i| {
            if (ch == '&' or (ch == '%' and (i + 2 >= raw.len or !std.ascii.isHex(raw[i + 1]) or !std.ascii.isHex(raw[i + 2])))) return error.InvalidList;
        }
        const key = std.Uri.percentDecodeInPlace(try a.dupe(u8, raw));
        if (!std.mem.startsWith(u8, key, prefix) or key.len > 1024 or !std.unicode.utf8ValidateSlice(key)) return error.InvalidList;
        try objects.append(a, .{ .key = key, .size = try std.fmt.parseInt(u64, try tag(item, "Size"), 10) });
    }
    if (count != objects.items.len - before or count > 1000) return error.InvalidList;
    const truncated = try tag(xml, "IsTruncated");
    if (eq(u8, truncated, "false") and std.mem.indexOf(u8, xml, "<NextContinuationToken>") == null) return null;
    if (!eq(u8, truncated, "true")) return error.InvalidList;
    const token = try tag(xml, "NextContinuationToken");
    if (token.len == 0 or token.len > 8192 or std.mem.indexOfScalar(u8, token, '&') != null) return error.InvalidNextToken;
    return try a.dupe(u8, token);
}

test "a complete URL-encoded listing, malformed pages and missing continuation" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var entries: std.ArrayList(Object) = .empty;
    const head = "<ListBucketResult><EncodingType>url</EncodingType><KeyCount>1</KeyCount><IsTruncated>true</IsTruncated>";
    const tail = "</ListBucketResult>";
    const item = "<Contents><Key>a%2F%ED%95%9C%2B%252F</Key><Size>7</Size></Contents>";
    try std.testing.expectEqualStrings("t+/=", (try parsePage(a, &entries, "a/", head ++ item ++ "<NextContinuationToken>t+/=</NextContinuationToken>" ++ tail)).?);
    try std.testing.expectEqualStrings("a/한+%2F", entries.items[0].key);
    try std.testing.expectError(error.InvalidList, parsePage(a, &entries, "a/", head ++ item ++ tail));
    try std.testing.expectError(error.InvalidList, parsePage(a, &entries, "a/", head ++ tail));
    try std.testing.expectError(error.InvalidList, parsePage(a, &entries, "b/", head ++ item ++ tail));
}

test "AWS S3 query example and bounded temporary grants" {
    const testing = std.testing;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var client = try api.Client.init(testing.allocator, testing.io, "us-east-1");
    defer client.deinit();
    client.credentials = .{ .access_key = "AKIAIOSFODNN7EXAMPLE", .secret = "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY" };
    // AWS's 2013 reference uses the global endpoint, not a regional hostname.
    const b: Bucket = .{ .client = &client, .host = "examplebucket.s3.amazonaws.com", .root = "/" };
    var headers = [_]std.http.Header{.{ .name = "host", .value = b.host }};
    const url = try b.presign(a, .GET, "test.txt", 1369353600, 86400, null, &headers);
    try testing.expect(std.mem.endsWith(u8, url, "&X-Amz-Signature=aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404"));
    client.credentials.?.session_token = "s+/=";
    const link = try b.presignDownload(a, "a b/+%.txt", .{ .expires_s = 30, .version_id = "v+/=" });
    for ([_]S{ "a%20b/%2B%25.txt?", "X-Amz-Security-Token=s%2B%2F%3D&", "&versionId=v%2B%2F%3D&" }) |fragment|
        try testing.expect(std.mem.indexOf(u8, link, fragment) != null);
    const upload = try b.presignUpload(a, "new", .{ .expires_s = 60, .size = 99, .content_type = "text/plain", .sha256 = @splat(0) });
    try testing.expect(std.mem.indexOf(u8, upload.url, "SignedHeaders=content-length%3Bcontent-type%3Bhost%3Bif-none-match%3Bx-amz-checksum-sha256&") != null);
    try testing.expectEqualStrings("99", upload.headers[0].value);
    const kms = try b.presignUpload(a, "new", .{ .expires_s = 60, .size = 99, .content_type = "text/plain", .sha256 = @splat(0), .encryption = .{ .kms = "alias/example" } });
    try testing.expect(std.mem.indexOf(u8, kms.url, "x-amz-server-side-encryption%3Bx-amz-server-side-encryption-aws-kms-key-id&") != null);
    try testing.expectEqualStrings("aws:kms", kms.headers[5].value);
    try testing.expectEqualStrings("alias/example", kms.headers[6].value);
    try testing.expectError(error.InvalidExpiry, b.presignDownload(a, "k", .{ .expires_s = 604801 }));
    try testing.expectError(error.InvalidKey, b.presignDownload(a, "a/../x", .{ .expires_s = 1 }));
    client.credentials.?.expiration_unix = 1369353610;
    try testing.expectError(error.InvalidExpiry, b.presign(a, .GET, "k", 1369353600, 11, null, &headers));
}

test "S3 verified downloads compare binary contents and length" {
    try verifyContents("a\x00b", "a\x00b");
    try std.testing.expectError(error.ObjectMismatch, verifyContents("a\x00b", "a\x00c"));
    try std.testing.expectError(error.ObjectMismatch, verifyContents("ab", "a"));
}

test "S3 file downloads require a matching full-object SHA256" {
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash("hello", &digest, .{});
    var encoded: [44]u8 = undefined;
    const text = std.base64.standard.Encoder.encode(&encoded, &digest);
    try verifySha256(digest, null, text, "FULL_OBJECT");
    try verifySha256(digest, digest, null, null);
    try std.testing.expectError(error.MissingChecksum, verifySha256(digest, null, null, null));
    try std.testing.expectError(error.UnsupportedChecksumType, verifySha256(digest, null, text, "COMPOSITE"));
    try std.testing.expectError(error.InvalidChecksum, verifySha256(digest, null, "bad", null));
    var changed = digest;
    changed[0] ^= 1;
    try std.testing.expectError(error.ChecksumMismatch, verifySha256(changed, null, text, null));
    try std.testing.expectError(error.ChecksumMismatch, verifySha256(digest, changed, null, null));
}

test "S3 parallel downloads split an object without gaps or overlap" {
    for ([_]u64{ 1, 9, 10, 11, 20, 25 }) |size| {
        const count: usize = @intCast(try std.math.divCeil(u64, size, 10));
        var next: u64 = 0;
        for (0..count) |index| {
            const range = rangeAt(size, 10, index);
            try std.testing.expectEqual(next, range.first);
            try std.testing.expect(range.last >= range.first and range.last - range.first < 10);
            next = range.last + 1;
        }
        try std.testing.expectEqual(size, next);
    }
}
