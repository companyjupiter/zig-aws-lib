//! Convert Zig structs to and from typed DynamoDB attribute maps.
//! Allocations belong to the supplied arena; it must outlive the result.
const std = @import("std");
const typed = @import("../../core/typed.zig");
const A = std.mem.Allocator;
const Value = typed.AttributeValue;
pub const AttributeMap = typed.AttributeMap;
/// Marks bytes as DynamoDB B rather than the UTF-8 S used by byte slices.
pub const Binary = struct { bytes: []const u8 };
/// Preserves an exact DynamoDB decimal without converting through a binary float.
pub const Number = struct { text: []const u8 };
pub const Error = A.Error || error{
    DepthExceeded,
    ExpectedStruct,
    InvalidBinaryEncoding,
    InvalidEnumValue,
    InvalidListLength,
    InvalidNull,
    InvalidNumber,
    InvalidUtf8,
    MissingField,
    NumberOutOfRange,
    TypeMismatch,
    UnknownAttribute,
    UnsupportedType,
};

pub const DecodeOptions = struct { ignore_unknown_fields: bool = false };

/// Copies strings and binary data into the caller's arena.
pub fn marshal(a: A, value: anytype) !AttributeMap {
    const encoded = try encodeValue(a, value, 0);
    return switch (encoded) {
        .M => |map| map,
        else => error.ExpectedStruct,
    };
}

/// All decoded strings, binary values and lists are allocated in the caller's arena.
pub fn unmarshal(comptime T: type, a: A, attributes: AttributeMap, options: DecodeOptions) !T {
    if (@typeInfo(T) != .@"struct" or T == Binary or T == Number) return error.ExpectedStruct;
    return decodeValue(T, a, .{ .M = attributes }, options, 0);
}

fn encodeValue(a: A, value: anytype, depth: usize) Error!Value {
    try checkDepth(depth);
    const T = @TypeOf(value);
    if (T == Binary) {
        const encoder = std.base64.standard.Encoder;
        const bytes = try a.alloc(u8, encoder.calcSize(value.bytes.len));
        return .{ .B = encoder.encode(bytes, value.bytes) };
    }
    if (T == Number) {
        try validateNumber(value.text);
        return .{ .N = try a.dupe(u8, value.text) };
    }
    return switch (@typeInfo(T)) {
        .bool => .{ .BOOL = value },
        .int => blk: {
            const number = try std.fmt.allocPrint(a, "{d}", .{value});
            try validateNumber(number);
            break :blk .{ .N = number };
        },
        .float => blk: {
            if (!std.math.isFinite(value)) return error.InvalidNumber;
            const number = try std.fmt.allocPrint(a, "{d}", .{value});
            try validateNumber(number);
            break :blk .{ .N = number };
        },
        .@"enum" => .{ .S = try a.dupe(u8, @tagName(value)) },
        .optional => if (value) |item| try encodeValue(a, item, depth) else .{ .NULL = true },
        .pointer => |p| blk: {
            if (p.size != .slice or p.sentinel_ptr != null or p.attrs.@"volatile" or p.attrs.@"align" != null or (p.attrs.@"addrspace" orelse .generic) != .generic) return error.UnsupportedType;
            if (p.child == u8) {
                if (!std.unicode.utf8ValidateSlice(value)) return error.InvalidUtf8;
                break :blk .{ .S = try a.dupe(u8, value) };
            }
            const list = try a.alloc(Value, value.len);
            for (value, 0..) |item, i| list[i] = try encodeValue(a, item, depth + 1);
            break :blk .{ .L = list };
        },
        .array => |info| blk: {
            if (info.sentinel_ptr != null) return error.UnsupportedType;
            const list = try a.alloc(Value, info.len);
            for (value, 0..) |item, i| list[i] = try encodeValue(a, item, depth + 1);
            break :blk .{ .L = list };
        },
        .@"struct" => |info| blk: {
            var map: AttributeMap = .{};
            inline for (info.field_names, info.field_types, info.field_attrs) |name, _, attrs| {
                if (attrs.@"comptime") return error.UnsupportedType;
                try map.map.put(a, name, try encodeValue(a, @field(value, name), depth + 1));
            }
            break :blk .{ .M = map };
        },
        else => error.UnsupportedType,
    };
}

fn decodeValue(comptime T: type, a: A, value: Value, options: DecodeOptions, depth: usize) Error!T {
    try checkDepth(depth);
    if (T == Binary) {
        const encoded = switch (value) {
            .B => |bytes| bytes,
            else => return error.TypeMismatch,
        };
        const decoder = std.base64.standard.Decoder;
        const length = decoder.calcSizeForSlice(encoded) catch return error.InvalidBinaryEncoding;
        const bytes = try a.alloc(u8, length);
        decoder.decode(bytes, encoded) catch return error.InvalidBinaryEncoding;
        return .{ .bytes = bytes };
    }
    if (T == Number) {
        const number = switch (value) {
            .N => |v| v,
            else => return error.TypeMismatch,
        };
        try validateNumber(number);
        return .{ .text = try a.dupe(u8, number) };
    }
    return switch (@typeInfo(T)) {
        .bool => switch (value) {
            .BOOL => |v| v,
            else => error.TypeMismatch,
        },
        .int => blk: {
            const number = switch (value) {
                .N => |v| v,
                else => return error.TypeMismatch,
            };
            try validateNumber(number);
            break :blk std.fmt.parseInt(T, number, 10) catch |err| switch (err) {
                error.Overflow => return error.NumberOutOfRange,
                else => return error.InvalidNumber,
            };
        },
        .float => blk: {
            const number = switch (value) {
                .N => |v| v,
                else => return error.TypeMismatch,
            };
            try validateNumber(number);
            const parsed = std.fmt.parseFloat(T, number) catch return error.InvalidNumber;
            if (!std.math.isFinite(parsed)) return error.NumberOutOfRange;
            if (parsed == 0 and hasNonZeroDigit(number)) return error.NumberOutOfRange;
            break :blk parsed;
        },
        .@"enum" => blk: {
            const text = switch (value) {
                .S => |v| v,
                else => return error.TypeMismatch,
            };
            break :blk std.meta.stringToEnum(T, text) orelse return error.InvalidEnumValue;
        },
        .optional => |info| blk: {
            if (value == .NULL) {
                if (!value.NULL) return error.InvalidNull;
                break :blk null;
            }
            break :blk try decodeValue(info.child, a, value, options, depth);
        },
        .pointer => |p| blk: {
            if (p.size != .slice or p.sentinel_ptr != null or p.attrs.@"volatile" or p.attrs.@"align" != null or (p.attrs.@"addrspace" orelse .generic) != .generic) return error.UnsupportedType;
            if (p.child == u8) {
                const text = switch (value) {
                    .S => |v| v,
                    else => return error.TypeMismatch,
                };
                if (!std.unicode.utf8ValidateSlice(text)) return error.InvalidUtf8;
                break :blk try a.dupe(u8, text);
            }
            const source = switch (value) {
                .L => |v| v,
                else => return error.TypeMismatch,
            };
            const list = try a.alloc(p.child, source.len);
            for (source, 0..) |item, i| list[i] = try decodeValue(p.child, a, item, options, depth + 1);
            break :blk list;
        },
        .array => |info| blk: {
            if (info.sentinel_ptr != null) return error.UnsupportedType;
            const source = switch (value) {
                .L => |v| v,
                else => return error.TypeMismatch,
            };
            if (source.len != info.len) return error.InvalidListLength;
            var result: T = undefined;
            for (source, 0..) |item, i| result[i] = try decodeValue(info.child, a, item, options, depth + 1);
            break :blk result;
        },
        .@"struct" => |info| blk: {
            const map = switch (value) {
                .M => |v| v,
                else => return error.TypeMismatch,
            };
            if (!options.ignore_unknown_fields) {
                var iterator = map.map.iterator();
                while (iterator.next()) |entry| {
                    var known = false;
                    inline for (info.field_names) |name| {
                        if (std.mem.eql(u8, name, entry.key_ptr.*)) known = true;
                    }
                    if (!known) return error.UnknownAttribute;
                }
            }
            var result: T = undefined;
            inline for (info.field_names, info.field_types, info.field_attrs) |name, Field, attrs| {
                if (attrs.@"comptime") return error.UnsupportedType;
                if (map.map.get(name)) |item| {
                    @field(result, name) = try decodeValue(Field, a, item, options, depth + 1);
                } else if (attrs.defaultValue(Field)) |default| {
                    @field(result, name) = default;
                } else if (@typeInfo(Field) == .optional) {
                    @field(result, name) = null;
                } else return error.MissingField;
            }
            break :blk result;
        },
        else => error.UnsupportedType,
    };
}

fn checkDepth(depth: usize) !void {
    if (depth > 32) return error.DepthExceeded;
}

fn hasNonZeroDigit(text: []const u8) bool {
    for (text) |ch| {
        if (ch == 'e' or ch == 'E') break;
        if (ch >= '1' and ch <= '9') return true;
    }
    return false;
}

/// DynamoDB permits at most 38 significant digits and exponents -130 through 125.
fn validateNumber(text: []const u8) !void {
    if (text.len == 0) return error.InvalidNumber;
    var i: usize = 0;
    if (text[i] == '-' or text[i] == '+') i += 1;
    var digits: usize = 0;
    var before_dot: usize = 0;
    var first: ?usize = null;
    var last: usize = 0;
    var dot = false;
    while (i < text.len and text[i] != 'e' and text[i] != 'E') : (i += 1) {
        const ch = text[i];
        if (ch == '.') {
            if (dot) return error.InvalidNumber;
            dot = true;
            continue;
        }
        if (!std.ascii.isDigit(ch)) return error.InvalidNumber;
        if (!dot) before_dot += 1;
        if (ch != '0') {
            if (first == null) first = digits;
            last = digits;
        }
        digits += 1;
    }
    if (digits == 0) return error.InvalidNumber;
    var exponent: i32 = 0;
    if (i < text.len) {
        i += 1;
        var negative = false;
        if (i < text.len and (text[i] == '+' or text[i] == '-')) {
            negative = text[i] == '-';
            i += 1;
        }
        if (i == text.len) return error.InvalidNumber;
        while (i < text.len) : (i += 1) {
            if (!std.ascii.isDigit(text[i])) return error.InvalidNumber;
            exponent = @min(10_000, exponent * 10 + @as(i32, text[i] - '0'));
        }
        if (negative) exponent = -exponent;
    }
    if (first) |start| {
        if (last - start + 1 > 38) return error.NumberOutOfRange;
        const adjusted = @as(i64, exponent) + @as(i64, @intCast(before_dot)) - @as(i64, @intCast(start)) - 1;
        if (adjusted < -130 or adjusted > 125) return error.NumberOutOfRange;
    }
}

const TestRecord = struct {
    id: []const u8,
    count: u8,
    price: f64,
    exact: Number,
    payload: Binary,
    enabled: bool,
    state: enum { open, closed },
    nested: struct { label: []const u8 },
    values: []const u16,
    note: ?[]const u8,
};

fn allocationRoundTrip(gpa: A) !void {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const value: TestRecord = .{ .id = "abc", .count = 42, .price = 1.25, .exact = .{ .text = "12345678901234567890123456789012345678" }, .payload = .{ .bytes = "\x00\xff" }, .enabled = true, .state = .open, .nested = .{ .label = "inside" }, .values = &.{ 1, 300 }, .note = null };
    const attributes = try marshal(a, value);
    _ = try unmarshal(TestRecord, a, attributes, .{});
}

test "Dynamo mapper round trips typed fields and copies data" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var id = [_]u8{ 'a', 'b', 'c' };
    var binary = [_]u8{ 0, 255 };
    const value: TestRecord = .{ .id = &id, .count = 42, .price = 1.25, .exact = .{ .text = "12345678901234567890123456789012345678" }, .payload = .{ .bytes = &binary }, .enabled = true, .state = .open, .nested = .{ .label = "inside" }, .values = &.{ 1, 300 }, .note = null };
    const attributes = try marshal(a, value);
    id[0] = 'x';
    binary[0] = 1;
    try std.testing.expectEqualStrings("abc", attributes.map.get("id").?.S);
    try std.testing.expectEqualStrings("AP8=", attributes.map.get("payload").?.B);
    try std.testing.expect(attributes.map.get("note").? == .NULL);
    const decoded = try unmarshal(TestRecord, a, attributes, .{});
    try std.testing.expectEqualStrings("abc", decoded.id);
    try std.testing.expectEqualSlices(u8, &.{ 0, 255 }, decoded.payload.bytes);
    try std.testing.expectEqual(@as(u8, 42), decoded.count);
    try std.testing.expectEqual(@as(f64, 1.25), decoded.price);
    try std.testing.expectEqualStrings("12345678901234567890123456789012345678", decoded.exact.text);
    try std.testing.expect(decoded.enabled and decoded.state == .open and decoded.note == null);
    try std.testing.expectEqualStrings("inside", decoded.nested.label);
    try std.testing.expectEqualSlices(u16, &.{ 1, 300 }, decoded.values);
}

test "Dynamo mapper checks missing ranges and unknown fields" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const Model = struct { count: u8, note: ?[]const u8, flag: bool = true };
    var map: AttributeMap = .{};
    try std.testing.expectError(error.MissingField, unmarshal(Model, a, map, .{}));
    try map.map.put(a, "count", .{ .N = "256" });
    try std.testing.expectError(error.NumberOutOfRange, unmarshal(Model, a, map, .{}));
    try map.map.put(a, "count", .{ .N = "nope" });
    try std.testing.expectError(error.InvalidNumber, unmarshal(Model, a, map, .{}));
    try map.map.put(a, "count", .{ .N = "1" });
    try map.map.put(a, "extra", .{ .S = "extra" });
    try std.testing.expectError(error.UnknownAttribute, unmarshal(Model, a, map, .{}));
    const decoded = try unmarshal(Model, a, map, .{ .ignore_unknown_fields = true });
    try std.testing.expect(decoded.count == 1 and decoded.note == null and decoded.flag);
    var inner: AttributeMap = .{};
    try inner.map.put(a, "n", .{ .N = "2" });
    try inner.map.put(a, "unexpected", .{ .BOOL = true });
    var nested: AttributeMap = .{};
    try nested.map.put(a, "inner", .{ .M = inner });
    const Nested = struct { inner: struct { n: u8 } };
    try std.testing.expectError(error.UnknownAttribute, unmarshal(Nested, a, nested, .{}));
    const ignored = try unmarshal(Nested, a, nested, .{ .ignore_unknown_fields = true });
    try std.testing.expectEqual(@as(u8, 2), ignored.inner.n);
    const Unsupported = struct { pointer: *const u8 };
    const byte: u8 = 1;
    try std.testing.expectError(error.UnsupportedType, marshal(a, Unsupported{ .pointer = &byte }));
    var sentinel_map: AttributeMap = .{};
    try sentinel_map.map.put(a, "text", .{ .S = "abc" });
    try std.testing.expectError(error.UnsupportedType, unmarshal(struct { text: [:0]const u8 }, a, sentinel_map, .{}));
    try std.testing.expectError(error.ExpectedStruct, marshal(a, @as(u8, 1)));
    try std.testing.expectError(error.InvalidUtf8, marshal(a, struct { s: []const u8 }{ .s = "\xff" }));
    try std.testing.expectError(error.InvalidNumber, marshal(a, struct { n: f64 }{ .n = std.math.nan(f64) }));
    try map.map.put(a, "count", .{ .S = "1" });
    try std.testing.expectError(error.TypeMismatch, unmarshal(Model, a, map, .{ .ignore_unknown_fields = true }));
    var invalid: AttributeMap = .{};
    try invalid.map.put(a, "blob", .{ .B = "@invalid" });
    try std.testing.expectError(error.InvalidBinaryEncoding, unmarshal(struct { blob: Binary }, a, invalid, .{}));
    const ArrayModel = struct { values: [2]u16 };
    const array_map = try marshal(a, ArrayModel{ .values = .{ 7, 9 } });
    const array_result = try unmarshal(ArrayModel, a, array_map, .{});
    try std.testing.expectEqualSlices(u16, &.{ 7, 9 }, &array_result.values);
    var short: AttributeMap = .{};
    try short.map.put(a, "values", .{ .L = &.{.{ .N = "7" }} });
    try std.testing.expectError(error.InvalidListLength, unmarshal(ArrayModel, a, short, .{}));
}

test "Dynamo mapper propagates allocation failure" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, allocationRoundTrip, .{});
}

test "Dynamo mapper enforces DynamoDB numeric limits" {
    try validateNumber("0");
    try validateNumber("1e-130");
    try validateNumber("9.9999999999999999999999999999999999999e125");
    try validateNumber("100000000000000000000000000000000000000");
    try std.testing.expectError(error.NumberOutOfRange, validateNumber("123456789012345678901234567890123456789"));
    try std.testing.expectError(error.NumberOutOfRange, validateNumber("1e-131"));
    try std.testing.expectError(error.NumberOutOfRange, validateNumber("1e126"));
    try std.testing.expectError(error.InvalidNumber, validateNumber("1e+"));
    try std.testing.expectError(error.InvalidNumber, validateNumber("1..2"));
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectError(error.NumberOutOfRange, marshal(arena.allocator(), struct { n: f64 }{ .n = 1e130 }));
    try std.testing.expectError(error.NumberOutOfRange, marshal(arena.allocator(), struct { n: u128 }{ .n = std.math.maxInt(u128) }));
    var tiny: AttributeMap = .{};
    try tiny.map.put(arena.allocator(), "n", .{ .N = "1e-130" });
    try std.testing.expectError(error.NumberOutOfRange, unmarshal(struct { n: f32 }, arena.allocator(), tiny, .{}));
}

test "Dynamo mapper limits depth" {
    try checkDepth(32);
    try std.testing.expectError(error.DepthExceeded, checkDepth(33));
    const Node = struct { children: []const @This() };
    var nodes: [20]Node = undefined;
    nodes[19] = .{ .children = &.{} };
    var i: usize = 19;
    while (i > 0) {
        i -= 1;
        nodes[i] = .{ .children = nodes[i + 1 ..][0..1] };
    }
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectError(error.DepthExceeded, marshal(arena.allocator(), nodes[0]));
}
