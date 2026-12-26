const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;
const S = []const u8;
const transport = @import("transport");

pub const Request = struct {
    origin: S,
    path: S,
    headers: []const std.http.Header,
    body: S = "",
    method: std.http.Method = .GET,
};

/// Starts a request on a connection that sends small writes at once. Otherwise the end of a
/// TLS handshake or upload waits until the server acknowledges the write before it, about
/// 40 ms on Linux. std.http does not set this. On Windows the system default stays.
pub fn open(http: *std.http.Client, method: std.http.Method, uri: std.Uri, options: std.http.Client.RequestOptions) !std.http.Client.Request {
    const req = try http.request(method, uri, options);
    if (builtin.os.tag != .windows) {
        const on: c_int = 1;
        // Not std.posix.setsockopt: macOS returns EINVAL if the server has already closed
        // the connection, which std treats as unreachable. The request then reports the failure.
        _ = std.posix.system.setsockopt(req.connection.?.stream_reader.stream.socket.handle, std.posix.IPPROTO.TCP, std.posix.TCP.NODELAY, std.mem.asBytes(&on), @sizeOf(c_int));
    }
    return req;
}

/// The caller owns the arena. Cancel and join the losing task before returning.
pub fn fetch(a: std.mem.Allocator, io: Io, request: Request) !S {
    const Event = union(enum) { result: anyerror!S, timeout: void };
    var events: [2]Event = undefined;
    var race = Io.Select(Event).init(io, &events);
    defer race.cancelDiscard();
    try race.concurrent(.result, exchange, .{ a, io, request });
    try race.concurrent(.timeout, deadline, .{io});
    return switch (try race.await()) {
        .result => |result| result,
        .timeout => error.MetadataTimeout,
    };
}
fn deadline(io: Io) void {
    io.sleep(.fromSeconds(2), .awake) catch {};
}
fn exchange(a: std.mem.Allocator, io: Io, request: Request) anyerror!S {
    const origin = if (transport.loopback) try std.fmt.allocPrint(a, "http://127.0.0.1:{d}", .{transport.port}) else request.origin;
    const uri = try std.Uri.parse(try std.mem.concat(a, u8, &.{ origin, request.path }));
    var http = std.http.Client{ .allocator = a, .io = io };
    defer http.deinit();
    var req = try open(&http, request.method, uri, .{
        .redirect_behavior = .not_allowed,
        .keep_alive = false,
        .extra_headers = request.headers,
        .headers = .{ .accept_encoding = .omit },
    });
    defer req.deinit();
    if (request.method.requestHasBody()) {
        req.transfer_encoding = .{ .content_length = request.body.len };
        var body = try req.sendBody(&.{});
        try body.writer.writeAll(request.body);
        try body.end();
        try req.connection.?.flush();
    } else try req.sendBodiless();
    var response = try req.receiveHead(&.{});
    if (response.head.status == .unauthorized) return error.MetadataUnauthorized;
    if (response.head.status == .bad_request and request.method == .POST) {
        var buf: [4096]u8 = undefined;
        const data = try response.reader(&buf).allocRemaining(a, .limited(65536));
        const failure = try std.json.parseFromSliceLeaky(struct { @"error": S }, a, data, .{ .ignore_unknown_fields = true });
        if (std.mem.eql(u8, failure.@"error", "invalid_grant") or std.mem.eql(u8, failure.@"error", "invalid_client")) return error.SsoLoginRequired;
    }
    if (response.head.status != .ok) return error.MetadataUnavailable;
    var buffer: [4096]u8 = undefined;
    return response.reader(&buffer).allocRemaining(a, .limited(64 * 1024));
}

pub fn parse(a: std.mem.Allocator, body: S, now: i64) !@import("credentials.zig").Credentials {
    const Data = struct { AccessKeyId: S, SecretAccessKey: S, Token: S, Expiration: S };
    const data = try std.json.parseFromSliceLeaky(Data, a, body, .{ .ignore_unknown_fields = true });
    if (data.Token.len == 0) return error.InvalidCredentials;
    const keys = @import("credentials.zig").Credentials{
        .access_key = data.AccessKeyId,
        .secret = data.SecretAccessKey,
        .session_token = data.Token,
        .expiration_unix = try @import("../services/sts/root.zig").expiration(data.Expiration),
    };
    try keys.validate();
    if (keys.expiration_unix <= now) return error.ExpiredCredentials;
    return keys;
}
