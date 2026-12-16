//! Sign the exact escaped target and normalized headers the transport sends.
//! Input is a prepared request or byte slices. Output is an authorization value or key material.
//! Source: zig-aws-lib, AWS Signature Version 4.
const std = @import("std");
const S = []const u8;
const Allocator = std.mem.Allocator;
/// Wire-independent header for callers that do not use an HTTP client.
pub const Header = struct { name: S, value: S };
pub const algorithm = "AWS4-HMAC-SHA256";
pub const terminator = "aws4_request";
const fmt = std.fmt.allocPrint;
pub const Credentials = struct {
    access_key: S,
    secret: S,
    session_token: S = "",
    expiration_unix: i64 = 0,

    pub fn validate(c: Credentials) !void {
        if (c.access_key.len == 0 or c.secret.len == 0 or c.secret.len > 128) return error.InvalidCredentials;
        for (c.access_key) |ch| if (!std.ascii.isAlphanumeric(ch)) return error.InvalidCredentials;
        for (c.session_token) |ch| if (ch < 33 or ch > 126) return error.InvalidCredentials;
    }
};

pub fn timestamp(seconds: i64) ![16]u8 {
    if (seconds < 0 or seconds > 253402300799) return error.InvalidTime;
    const epoch: std.time.epoch.EpochSeconds = .{ .secs = @intCast(seconds) };
    const year_day = epoch.getEpochDay().calculateYearDay();
    const month_day = year_day.calculateMonthDay();
    const day = epoch.getDaySeconds();
    var out: [16]u8 = undefined;
    _ = try std.fmt.bufPrint(&out, "{d:0>4}{d:0>2}{d:0>2}T{d:0>2}{d:0>2}{d:0>2}Z", .{
        year_day.year, month_day.month.numeric(), month_day.day_index + 1, day.getHoursIntoDay(), day.getMinutesIntoHour(), day.getSecondsIntoMinute(),
    });
    return out;
}

pub fn sha256(bytes: S) [64]u8 {
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
    return std.fmt.bytesToHex(digest, .lower);
}

fn hmac(key: S, data: S) [32]u8 {
    var digest: [32]u8 = undefined;
    std.crypto.auth.hmac.sha2.HmacSha256.create(&digest, data, key);
    return digest;
}

/// Raw key schedule for existing transports. The caller clears the returned key.
pub fn deriveSigningKey(secret: S, date: S, region: S, service: S) [32]u8 {
    // HMAC hashes keys longer than its block first. Feed the prefix and secret
    // separately in that case so there is no limit or truncation at the stack buffer.
    const Sha256 = std.crypto.hash.sha2.Sha256;
    var seed: [Sha256.block_length]u8 = undefined;
    defer std.crypto.secureZero(u8, &seed);
    const prefix = "AWS4";
    const n = if (secret.len > seed.len - prefix.len) blk: {
        var hash = Sha256.init(.{});
        hash.update(prefix);
        hash.update(secret);
        hash.final(seed[0..Sha256.digest_length]);
        break :blk Sha256.digest_length;
    } else blk: {
        @memcpy(seed[0..prefix.len], prefix);
        @memcpy(seed[prefix.len..][0..secret.len], secret);
        break :blk prefix.len + secret.len;
    };
    var key = hmac(seed[0..n], date);
    inline for (.{ region, service, terminator }) |component| key = hmac(&key, component);
    return key;
}

pub fn signWithKey(key: S, message: S) [64]u8 {
    return std.fmt.bytesToHex(hmac(key, message), .lower);
}

fn signRaw(secret: S, date: S, region: S, service: S, message: S) [64]u8 {
    var key = deriveSigningKey(secret, date, region, service);
    defer std.crypto.secureZero(u8, &key);
    return signWithKey(&key, message);
}

pub fn signature(secret: S, date: S, region: S, service: S, message: S) ![64]u8 {
    if (date.len != 8 or secret.len == 0 or secret.len > 128) return error.InvalidCredentials;
    return signRaw(secret, date, region, service, message);
}

const scope_fmt = "{s}/{s}/{s}/" ++ terminator;
const input_fmt = algorithm ++ "\n{s}\n{s}\n{s}";
const auth_fmt = algorithm ++ " Credential={s}/{s}, SignedHeaders={s}, Signature={s}";

/// Allocation-free building blocks for transports with caller-owned buffers.
pub fn credentialScope(date: S, region: S, service: S, out: []u8) error{NoSpaceLeft}!S {
    return std.fmt.bufPrint(out, scope_fmt, .{ date, region, service });
}

pub fn stringToSign(date: S, scope: S, canonical: S, out: []u8) error{NoSpaceLeft}!S {
    return std.fmt.bufPrint(out, input_fmt, .{ date, scope, &sha256(canonical) });
}

pub fn authorizationHeader(access_key: S, scope: S, names: S, digest: S, out: []u8) error{NoSpaceLeft}!S {
    return std.fmt.bufPrint(out, auth_fmt, .{ access_key, scope, names, digest });
}

pub fn writeEncoded(w: *std.Io.Writer, raw: S, comptime keep_slash: bool) error{WriteFailed}!void {
    const hex = "0123456789ABCDEF";
    for (raw) |c| {
        if (std.ascii.isAlphanumeric(c) or std.mem.indexOfScalar(u8, "-_.~", c) != null or (keep_slash and c == '/')) {
            try w.writeByte(c);
        } else try w.writeAll(&.{ '%', hex[c >> 4], hex[c & 15] });
    }
}

pub fn escape(a: Allocator, raw: S, comptime keep_slash: bool) !S {
    var out = std.Io.Writer.Allocating.init(a);
    try writeEncoded(&out.writer, raw, keep_slash);
    return out.written();
}

const Block = struct { names: S, fields: S };
/// Accept the transport's own mutable slice of name/value records. Sort it
/// in place without allocating or casting to a particular HTTP implementation.
pub fn canonicalHeaders(arena: Allocator, headers: anytype) !Block {
    const T = @TypeOf(headers[0]);
    const order = struct {
        fn less(_: void, x: T, y: T) bool {
            return std.mem.order(u8, x.name, y.name) == .lt;
        }
    };
    std.mem.sort(T, headers, {}, order.less);
    return headerBlock(arena, headers, true);
}

fn headerBlock(arena: Allocator, headers: anytype, comptime strict: bool) if (strict) error{ InvalidHeader, OutOfMemory, WriteFailed }!Block else error{WriteFailed}!Block {
    var names = std.Io.Writer.Allocating.init(arena);
    var canonical = std.Io.Writer.Allocating.init(arena);
    for (headers, 0..) |h, i| {
        if (strict) {
            if (h.name.len == 0 or (i > 0 and std.mem.eql(u8, headers[i - 1].name, h.name))) return error.InvalidHeader;
            for (h.name) |c| if (!std.ascii.isLower(c) and !std.ascii.isDigit(c) and c != '-') return error.InvalidHeader;
            // All current callers supply already-normalized ASCII values. Reject any
            // ambiguity instead of changing the signed bytes after canonicalization.
            if (h.value.len == 0 or h.value[0] == ' ' or h.value[h.value.len - 1] == ' ' or
                std.mem.indexOf(u8, h.value, "  ") != null) return error.InvalidHeader;
            for (h.value) |c| if (c < 32 or c > 126) return error.InvalidHeader;
        }
        try canonical.writer.print("{s}:{s}\n", .{ h.name, if (strict) h.value else std.mem.trim(u8, h.value, " ") });
        if (i != 0) try names.writer.writeByte(';');
        try names.writer.writeAll(h.name);
    }
    return .{ .names = names.written(), .fields = canonical.written() };
}

pub fn writePresignFields(w: *std.Io.Writer, creds: Credentials, scope: S, date: S, seconds: u32, names: S) !void {
    try w.writeAll("X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=");
    try writeEncoded(w, creds.access_key, false);
    try w.writeAll("%2F");
    try writeEncoded(w, scope, false);
    try w.print("&X-Amz-Date={s}&X-Amz-Expires={d}", .{ date, seconds });
    if (creds.session_token.len != 0) {
        try w.writeAll("&X-Amz-Security-Token=");
        try writeEncoded(w, creds.session_token, false);
    }
    try w.writeAll("&X-Amz-SignedHeaders=");
    try writeEncoded(w, names, false);
}

pub fn authorization(arena: Allocator, method: anytype, path: S, query: S, headers: anytype, hash: S, date: S, region: S, service: S, creds: Credentials) !S {
    if (date.len != 16) return error.InvalidTime;
    try creds.validate();
    const block = try canonicalHeaders(arena, headers);
    return finish(arena, @tagName(method), path, query, block, hash, date, date[0..8], region, service, creds);
}

/// Low-level adapter for an existing HTTP stack. Caller owns credential, date,
/// and header validation, including lowercase sort order and session headers.
/// Only leading and trailing spaces are stripped from each header value.
pub fn signPrepared(arena: Allocator, method: S, path: S, query: S, headers: []const Header, hash: S, date: S, stamp: S, region: S, service: S, creds: Credentials) error{OutOfMemory}!S {
    const block = headerBlock(arena, headers, false) catch return error.OutOfMemory;
    return finish(arena, method, path, query, block, hash, date, stamp, region, service, creds);
}

fn finish(arena: Allocator, method: S, path: S, query: S, block: Block, hash: S, date: S, stamp: S, region: S, service: S, creds: Credentials) error{OutOfMemory}!S {
    const canonical = try fmt(arena, "{s}\n{s}\n{s}\n{s}\n{s}\n{s}", .{ method, path, query, block.fields, block.names, hash });
    const scope = try fmt(arena, scope_fmt, .{ stamp, region, service });
    const input = try fmt(arena, input_fmt, .{ date, scope, &sha256(canonical) });
    const digest = signRaw(creds.secret, stamp, region, service, input);
    return fmt(arena, auth_fmt, .{
        creds.access_key, scope, block.names, &digest,
    });
}

test "S3 GET test.txt with Range, AWS signing example" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const date = "20130524T000000Z";
    const hash = sha256("");
    var headers = [_]Header{
        .{ .name = "range", .value = "bytes=0-9" },
        .{ .name = "x-amz-content-sha256", .value = &hash },
        .{ .name = "host", .value = "examplebucket.s3.amazonaws.com" },
        .{ .name = "x-amz-date", .value = date },
    };
    const example: Credentials = .{ .access_key = "AKIAIOSFODNN7EXAMPLE", .secret = "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY", .session_token = "" };
    const signed = try authorization(a, .GET, "/test.txt", "", &headers, &hash, date, "us-east-1", "s3", example);
    const Method = enum { GET };
    const Field = struct { value: S, name: S, marker: bool = true };
    var custom: [headers.len]Field = undefined;
    for (headers, 0..) |h, i| custom[headers.len - i - 1] = .{ .value = h.value, .name = h.name };
    try std.testing.expectEqualStrings(signed, try authorization(a, Method.GET, "/test.txt", "", &custom, &hash, date, "us-east-1", "s3", example));
    try std.testing.expectEqualStrings("host", custom[0].name);
    try std.testing.expectEqualStrings("AWS4-HMAC-SHA256 Credential=AKIAIOSFODNN7EXAMPLE/20130524/us-east-1/s3/aws4_request, SignedHeaders=host;range;x-amz-content-sha256;x-amz-date, Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41", signed);
    headers[0].value = "host\r\nother:x";
    try std.testing.expectError(error.InvalidHeader, authorization(a, .GET, "/test.txt", "", &headers, &hash, date, "us-east-1", "s3", example));
    try std.testing.expectEqualStrings("a//%ED%95%9C%20%2B%25", try escape(a, "a//한 +%", true));
    try std.testing.expectEqualStrings("a%2F%2B%3D", try escape(a, "a/+=", false));
}
test "raw key reduction at the SHA-256 block boundary" {
    // Cross-checked with independent HMAC-SHA256 vectors.
    inline for (.{ 60, 61, 252 }, .{
        "0de7c90c59b50aecf439414dbc740761626a354d56512568989ae582ef69837f",
        "2565920aca9d1ec52704f2ff1511ea4e6ed0cc0d5b1db73f3fee9cf687549dee",
        "242b482893e72400cfd65b60c252c288fcc3906573be24325935fe9c94a2185e",
    }) |length, expected| {
        const secret: [length]u8 = @splat(97);
        const key = deriveSigningKey(&secret, "20260101", "us-east-1", "s3");
        try std.testing.expectEqualStrings(expected, &signWithKey(&key, "text"));
    }
}

test "prepared headers agree with fixed buffers and enforce space limits" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const date = "20260101T000000Z";
    const stamp = date[0..8];
    const hash = sha256("");
    const headers = [_]Header{.{ .name = "host", .value = " example " }};
    const creds: Credentials = .{ .access_key = "EXAMPLE", .secret = "secret" };
    const prepared = try signPrepared(arena.allocator(), "GET", "/", "", &headers, &hash, date, stamp, "us-east-1", "s3", creds);
    var scope_buf: [64]u8 = undefined;
    const scope = try credentialScope(stamp, "us-east-1", "s3", &scope_buf);
    var msg_buf: [256]u8 = undefined;
    const msg = try stringToSign(date, scope, try fmt(arena.allocator(), "GET\n/\n\nhost:example\n\nhost\n{s}", .{&hash}), &msg_buf);
    const digest = try signature(creds.secret, stamp, "us-east-1", "s3", msg);
    var out: [256]u8 = undefined;
    try std.testing.expectEqualStrings(prepared, try authorizationHeader("EXAMPLE", scope, "host", &digest, &out));
    try std.testing.expectError(error.NoSpaceLeft, authorizationHeader("EXAMPLE", scope, "host", &digest, out[0 .. prepared.len - 1]));
    try std.testing.expectError(error.OutOfMemory, signPrepared(std.testing.failing_allocator, "GET", "/", "", &headers, &hash, date, stamp, "us-east-1", "s3", creds));
}
