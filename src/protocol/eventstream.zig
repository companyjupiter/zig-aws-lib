//! Decodes `application/vnd.amazon.eventstream` messages. Input is untrusted: every
//! length is checked before use, and nothing is allocated before the length checksum matches.
//! Format: https://smithy.io/2.0/aws/amazon-eventstream.html
const std = @import("std");
const S = []const u8;
const Io = std.Io;
const Crc32 = std.hash.Crc32;

const prelude_len = 12;
/// The prelude and the message checksum.
const overhead = prelude_len + 4;
const max_headers = 128 * 1024;
const max_payload = 24 * 1024 * 1024;

pub const Value = union(enum) {
    bool: bool,
    byte: i8,
    short: i16,
    int: i32,
    long: i64,
    bytes: S,
    string: S,
    /// Milliseconds since 1970.
    timestamp: i64,
    uuid: [16]u8,
};

pub const Header = struct { name: S, value: Value };

/// Borrows the bytes it was decoded from.
pub const Message = struct {
    /// Encoded headers, already validated.
    headers: S,
    payload: S,

    pub fn iterate(m: Message) Headers {
        return .{ .rest = m.headers };
    }

    /// Returns null if the header is missing. A name may appear only once.
    pub fn string(m: Message, name: S) error{InvalidEventStream}!?S {
        var found: ?S = null;
        var it = m.iterate();
        while (try it.next()) |header| {
            if (!std.mem.eql(u8, header.name, name)) continue;
            if (found != null or header.value != .string) return error.InvalidEventStream;
            found = header.value.string;
        }
        return found;
    }
};

pub const Headers = struct {
    rest: S,

    pub fn next(it: *Headers) error{InvalidEventStream}!?Header {
        if (it.rest.len == 0) return null;
        const name = try it.take((try it.take(1))[0]);
        if (name.len == 0) return error.InvalidEventStream;
        return .{ .name = name, .value = switch ((try it.take(1))[0]) {
            0 => .{ .bool = true },
            1 => .{ .bool = false },
            2 => .{ .byte = try it.int(i8) },
            3 => .{ .short = try it.int(i16) },
            4 => .{ .int = try it.int(i32) },
            5 => .{ .long = try it.int(i64) },
            6 => .{ .bytes = try it.take(try it.int(u16)) },
            7 => .{ .string = try it.take(try it.int(u16)) },
            8 => .{ .timestamp = try it.int(i64) },
            9 => .{ .uuid = (try it.take(16))[0..16].* },
            else => return error.InvalidEventStream,
        } };
    }

    fn take(it: *Headers, len: usize) error{InvalidEventStream}!S {
        if (len > it.rest.len) return error.InvalidEventStream;
        defer it.rest = it.rest[len..];
        return it.rest[0..len];
    }

    fn int(it: *Headers, comptime T: type) error{InvalidEventStream}!T {
        const size = @divExact(@bitSizeOf(T), 8);
        return std.mem.readInt(T, (try it.take(size))[0..size], .big);
    }
};

/// Returns the length of the message that starts with this prelude.
fn messageLen(prelude: *const [prelude_len]u8) error{ InvalidEventStream, EventChecksumMismatch }!usize {
    if (Crc32.hash(prelude[0..8]) != std.mem.readInt(u32, prelude[8..12], .big)) return error.EventChecksumMismatch;
    const total = std.mem.readInt(u32, prelude[0..4], .big);
    const headers = std.mem.readInt(u32, prelude[4..8], .big);
    if (total < overhead or headers > max_headers or headers > total - overhead) return error.InvalidEventStream;
    if (total - overhead - headers > max_payload) return error.InvalidEventStream;
    return total;
}

/// Decodes exactly one message.
pub fn decode(bytes: S) error{ InvalidEventStream, EventChecksumMismatch }!Message {
    if (bytes.len < overhead or try messageLen(bytes[0..prelude_len]) != bytes.len) return error.InvalidEventStream;
    const end = bytes.len - 4;
    if (Crc32.hash(bytes[0..end]) != std.mem.readInt(u32, bytes[end..][0..4], .big)) return error.EventChecksumMismatch;
    const split = prelude_len + std.mem.readInt(u32, bytes[4..8], .big);
    const message: Message = .{ .headers = bytes[prelude_len..split], .payload = bytes[split..end] };
    var it = message.iterate();
    while (try it.next()) |_| {}
    return message;
}

/// Reads one message into `buffer`, replacing its contents. Returns null if the input
/// ends before the first byte.
pub fn read(gpa: std.mem.Allocator, buffer: *std.ArrayList(u8), reader: *Io.Reader) !?Message {
    var prelude: [prelude_len]u8 = undefined;
    const got = try reader.readSliceShort(&prelude);
    if (got == 0) return null;
    if (got < prelude.len) return error.UnexpectedEndOfStream;
    const total = try messageLen(&prelude);
    buffer.clearRetainingCapacity();
    try buffer.ensureTotalCapacity(gpa, total);
    buffer.appendSliceAssumeCapacity(&prelude);
    const rest = buffer.addManyAsSliceAssumeCapacity(total - prelude.len);
    if (try reader.readSliceShort(rest) < rest.len) return error.UnexpectedEndOfStream;
    return try decode(buffer.items);
}

fn unhex(comptime hex: S) [hex.len / 2]u8 {
    var bytes: [hex.len / 2]u8 = undefined;
    _ = std.fmt.hexToBytes(&bytes, hex) catch unreachable;
    return bytes;
}

/// Encoded separately with Python's struct and zlib modules.
const every_type = unhex("0000007c000000681a693bcd017400016601046279746502ff0573686f727403fffe" ++
    "03696e7404fffffffd046c6f6e6705fffffffffffffffc056279746573060002000106737472696e67070002" ++
    "68690474696d65080000019b76daa800047575696409000102030405060708090a0b0c0d0e0f64617461f536e32f");

/// Recomputes both checksums, so a test reaches the check behind them.
fn seal(bytes: []u8) void {
    std.mem.writeInt(u32, bytes[8..12], Crc32.hash(bytes[0..8]), .big);
    const end = bytes.len - 4;
    std.mem.writeInt(u32, bytes[end..][0..4], Crc32.hash(bytes[0..end]), .big);
}

test "Event stream messages decode every header type" {
    const message = try decode(&every_type);
    try std.testing.expectEqualStrings("data", message.payload);
    var it = message.iterate();
    const expected = [_]Header{
        .{ .name = "t", .value = .{ .bool = true } },
        .{ .name = "f", .value = .{ .bool = false } },
        .{ .name = "byte", .value = .{ .byte = -1 } },
        .{ .name = "short", .value = .{ .short = -2 } },
        .{ .name = "int", .value = .{ .int = -3 } },
        .{ .name = "long", .value = .{ .long = -4 } },
        .{ .name = "bytes", .value = .{ .bytes = &.{ 0, 1 } } },
        .{ .name = "string", .value = .{ .string = "hi" } },
        .{ .name = "time", .value = .{ .timestamp = 1767225600000 } },
        .{ .name = "uuid", .value = .{ .uuid = .{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } } },
    };
    for (expected) |header| try std.testing.expectEqualDeep(header, (try it.next()).?);
    try std.testing.expect(try it.next() == null);
    try std.testing.expectEqualStrings("hi", (try message.string("string")).?);
    try std.testing.expect(try message.string("other") == null);
    try std.testing.expectError(error.InvalidEventStream, message.string("int"));

    const empty = try decode(&unhex("000000100000000005c248eb7d98c8ff"));
    try std.testing.expectEqual(0, empty.headers.len + empty.payload.len);

    // From https://docs.aws.amazon.com/transcribe/latest/dg/streaming-setting-up.html.
    const sample = "AAAAUwAAAEP1RHpYBTpkYXRlCAAAAWiXUkMLEDpjaHVuay1zaWduYXR1cmUGACCt6Zy+uymwEK2SrLp/zVBI5eGn83jdBwCaRUBJA+eaDafqjqI=";
    var bytes: [83]u8 = undefined;
    try std.base64.standard.Decoder.decode(&bytes, sample);
    var headers = (try decode(&bytes)).iterate();
    // 2019-01-29T01:56:17.291Z, as the page says.
    try std.testing.expectEqual(1548726977291, (try headers.next()).?.value.timestamp);
    const signature = (try headers.next()).?;
    try std.testing.expectEqualStrings(":chunk-signature", signature.name);
    try std.testing.expectEqual(32, signature.value.bytes.len);
}

test "Event stream checksums cover every byte" {
    for (0..every_type.len) |i| {
        var bytes = every_type;
        bytes[i] ^= 1;
        try std.testing.expectError(error.EventChecksumMismatch, decode(&bytes));
        var buffer: std.ArrayList(u8) = .empty;
        defer buffer.deinit(std.testing.allocator);
        var reader: Io.Reader = .fixed(&bytes);
        try std.testing.expectError(error.EventChecksumMismatch, read(std.testing.allocator, &buffer, &reader));
        // A damaged length must not reach the allocator.
        if (i < prelude_len) try std.testing.expectEqual(0, buffer.capacity);
    }
}

test "Event stream lengths are checked behind valid checksums" {
    const total = every_type.len;
    const Case = struct { total: u32, headers: u32 };
    for ([_]Case{
        .{ .total = 0, .headers = 0 },
        .{ .total = overhead - 1, .headers = 0 },
        .{ .total = total, .headers = total - overhead + 1 },
        .{ .total = total, .headers = std.math.maxInt(u32) },
        .{ .total = std.math.maxInt(u32), .headers = 0 },
        .{ .total = overhead + max_headers + 1, .headers = max_headers + 1 },
        .{ .total = overhead + max_payload + 1, .headers = 0 },
    }) |case| {
        var bytes = every_type;
        std.mem.writeInt(u32, bytes[0..4], case.total, .big);
        std.mem.writeInt(u32, bytes[4..8], case.headers, .big);
        seal(&bytes);
        try std.testing.expectError(error.InvalidEventStream, messageLen(bytes[0..prelude_len]));
        var reader: Io.Reader = .fixed(&bytes);
        var buffer: std.ArrayList(u8) = .empty;
        try std.testing.expectError(error.InvalidEventStream, read(std.testing.failing_allocator, &buffer, &reader));
    }
    // The largest message that the format allows.
    var prelude: [prelude_len + 4]u8 = undefined;
    std.mem.writeInt(u32, prelude[0..4], overhead + max_headers + max_payload, .big);
    std.mem.writeInt(u32, prelude[4..8], max_headers, .big);
    seal(&prelude);
    try std.testing.expectEqual(overhead + max_headers + max_payload, try messageLen(prelude[0..prelude_len]));
    // A message must fill its bytes exactly.
    try std.testing.expectError(error.InvalidEventStream, decode(&(every_type ++ .{0})));
    // Cutting the header block anywhere but between headers leaves a header incomplete.
    var ends: usize = 0;
    for (0..104) |headers| {
        var bytes = every_type;
        std.mem.writeInt(u32, bytes[4..8], @intCast(headers), .big);
        seal(&bytes);
        if (decode(&bytes)) |_| ends += 1 else |err| try std.testing.expectEqual(error.InvalidEventStream, err);
    }
    try std.testing.expectEqual(10, ends);
}

test "Event stream headers reject unknown types, empty names and repeated names" {
    for ([_]S{ "\x01a\x0a", "\x00\x00", "\x01a", "\x01", "\x01a\x07\x00\x02x", "\x01a\x09short" }) |headers| {
        var it: Headers = .{ .rest = headers };
        try std.testing.expectError(error.InvalidEventStream, it.next());
    }
    const repeated: Message = .{ .headers = "\x01a\x07\x00\x01x\x01a\x07\x00\x01y", .payload = "" };
    try std.testing.expectError(error.InvalidEventStream, repeated.string("a"));
}

test "Event stream reads messages split at every byte" {
    const a = std.testing.allocator;
    const two = every_type ++ every_type;
    var buffer: std.ArrayList(u8) = .empty;
    defer buffer.deinit(a);
    for (1..two.len) |cut| {
        var small: [16]u8 = undefined;
        var parts: std.testing.Reader = .init(&small, &.{ .{ .buffer = two[0..cut] }, .{ .buffer = two[cut..] } });
        for (0..2) |_| try std.testing.expectEqualStrings("data", (try read(a, &buffer, &parts.interface)).?.payload);
        try std.testing.expect(try read(a, &buffer, &parts.interface) == null);
        // Ending there instead must be an error unless it is the end of the first message.
        var short: Io.Reader = .fixed(two[0..cut]);
        if (cut >= every_type.len) _ = try read(a, &buffer, &short);
        if (cut == every_type.len) {
            try std.testing.expect(try read(a, &buffer, &short) == null);
        } else try std.testing.expectError(error.UnexpectedEndOfStream, read(a, &buffer, &short));
    }
}
