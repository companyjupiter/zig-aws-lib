//! Bedrock Runtime JSON calls, whole or streamed. Never retry inference automatically.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;

fn modelPath(a: Allocator, model_id: S, comptime action: S) !S {
    if (model_id.len == 0 or model_id.len > 2048 or std.mem.eql(u8, model_id, ".") or std.mem.eql(u8, model_id, "..")) return error.InvalidModelId;
    for (model_id) |ch| if (ch <= 32 or ch == 127) return error.InvalidModelId;
    return std.fmt.allocPrint(a, "/model/{s}/" ++ action, .{try sig.escape(a, model_id, false)});
}

pub fn converse(c: *api.Client, a: Allocator, model_id: S, request: anytype) !std.json.Value {
    return c.jsonAt(a, .Converse, try modelPath(a, model_id, "converse"), request, std.json.Value);
}

pub fn invokeModel(c: *api.Client, a: Allocator, model_id: S, request: anytype) !std.json.Value {
    return c.jsonAt(a, .InvokeModel, try modelPath(a, model_id, "invoke"), request, std.json.Value);
}

/// Sends a Converse request and returns its events as they arrive. `a` holds only the request
/// and can be reset once this returns. Release the stream with `deinit`.
pub fn converseStream(c: *api.Client, a: Allocator, model_id: S, request: anytype) !Stream {
    return open(c, a, .ConverseStream, try modelPath(a, model_id, "converse-stream"), request, "metadata");
}

/// Like `converseStream`, with the request and response format of the model. Each `chunk`
/// event holds one JSON value from the model.
pub fn invokeModelWithResponseStream(c: *api.Client, a: Allocator, model_id: S, request: anytype) !Stream {
    return open(c, a, .InvokeModelWithResponseStream, try modelPath(a, model_id, "invoke-with-response-stream"), request, "chunk");
}

fn open(c: *api.Client, a: Allocator, comptime op: api.Operation, path: S, request: anytype, last: S) !Stream {
    return .{ .last = last, .events = try c.stream(a, op, .{
        .host = try op.host(a, c.region),
        .path = path,
        .body = try json.encode(a, request),
        .extra = &.{.{ .name = "accept", .value = "application/vnd.amazon.eventstream" }},
    }) };
}

pub const Event = struct {
    /// The event name, such as `contentBlockDelta`, `messageStop` or `chunk`. New names can appear.
    type: S,
    data: std.json.Value,
};

/// Events of one response. Use it from one task at a time, and keep the client in place and
/// unused until `deinit`.
pub const Stream = struct {
    events: *api.EventStream,
    /// A response without this event is incomplete. AWS could add others after it.
    last: S,
    complete: bool = false,

    /// Waits for the next event and copies it to `a`, so it can be freed before the next call.
    /// Returns null only after a complete response. Every error is final: later calls repeat it.
    pub fn next(s: *Stream, a: Allocator) !?Event {
        const event = try s.events.next() orelse
            return if (s.complete) null else s.events.fail(error.UnexpectedEndOfStream);
        if (std.mem.eql(u8, event.type, s.last)) s.complete = true;
        return decode(a, event) catch |err| s.events.fail(err);
    }

    /// Can be called before the last event. This drops the connection instead of reading the rest.
    pub fn deinit(s: *Stream) void {
        s.events.deinit();
        s.* = undefined;
    }
};

fn decode(a: Allocator, event: api.EventStream.Event) !Event {
    var payload = event.payload;
    if (std.mem.eql(u8, event.type, "chunk")) {
        const encoded = (try json.decode(struct { bytes: S }, a, payload)).bytes;
        const bytes = try a.alloc(u8, try std.base64.standard.Decoder.calcSizeForSlice(encoded));
        try std.base64.standard.Decoder.decode(bytes, encoded);
        payload = bytes;
    }
    return .{ .type = try a.dupe(u8, event.type), .data = try json.decode(std.json.Value, a, payload) };
}

test "model ID is one path component on the wire and escaped again for signing" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const path = try modelPath(a, "example/abc:0", "converse");
    try std.testing.expectEqualStrings("/model/example%2Fabc%3A0/converse", path);
    try std.testing.expectEqualStrings("/model/example%252Fabc%253A0/converse", try sig.escape(a, path, true));
    try std.testing.expectError(error.InvalidModelId, modelPath(a, "..", "invoke"));
}

test "Bedrock chunks hold base64 JSON and other events plain JSON" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const chunk = try decode(a, .{ .type = "chunk", .payload = "{\"bytes\":\"eyJuIjoxfQ==\",\"p\":\"ab\"}" });
    try std.testing.expectEqualStrings("chunk", chunk.type);
    try std.testing.expectEqual(1, (chunk.data.object.get("n") orelse return error.MissingField).integer);
    const stop = try decode(a, .{ .type = "messageStop", .payload = "{\"stopReason\":\"end_turn\"}" });
    try std.testing.expectEqualStrings("end_turn", stop.data.object.get("stopReason").?.string);
    try std.testing.expectError(error.InvalidPadding, decode(a, .{ .type = "chunk", .payload = "{\"bytes\":\"eyJuIjoxfQ\"}" }));
}

test "Bedrock inference is sent once, whole or streamed" {
    inline for ([_]api.Operation{ .Converse, .InvokeModel, .ConverseStream, .InvokeModelWithResponseStream }) |op| {
        try std.testing.expectEqual(1, op.attempts());
        try std.testing.expectEqualStrings("bedrock", op.service());
        try std.testing.expectEqualStrings("application/json", op.contentType().?);
    }
}
