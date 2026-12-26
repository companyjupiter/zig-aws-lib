//! Region-scoped AWS client. Each concurrent task uses its own `Client.share`.
//! The caller owns each response arena.
const std = @import("std");
const sig = @import("sigv4.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;
const Header = std.http.Header;
const Io = std.Io;
const fmt = std.fmt.allocPrint;
const eq = std.mem.eql;
const transport = @import("transport");
const fixture = transport.loopback;
const fixture_tls = fixture and @hasDecl(transport, "tls") and transport.tls;

pub const Provider = @import("credentials.zig").Provider;
const OwnedKeys = @import("cache.zig").Owned;
const json_protocol = @import("../protocol/json.zig");
const eventstream = @import("../protocol/eventstream.zig");

pub const Operation = @import("operations.zig").Operation;

pub const Input = struct {
    host: S,
    path: S = "/",
    query: S = "",
    body: S = "",
    file: ?Io.File = null,
    hash: ?S = null,
    extra: []const Header = &.{},
    /// Optional caller-owned destination for a successful response body.
    response_writer: ?*Io.Writer = null,
    /// Maximum bytes read from a successful response, including streamed bodies.
    response_limit: usize = 8 * 1024 * 1024,
    /// Maximum buffered error-body bytes.
    error_limit: usize = 8 * 1024 * 1024,
    /// Set by `Client.stream`. Takes over the connection of a successful response.
    stream: ?*EventStream = null,
};

pub const ContentRange = struct {
    first: u64,
    last: u64,
    total: u64,

    fn number(raw: S) !u64 {
        if (raw.len == 0) return error.InvalidContentRange;
        for (raw) |c| if (!std.ascii.isDigit(c)) return error.InvalidContentRange;
        return std.fmt.parseInt(u64, raw, 10) catch error.InvalidContentRange;
    }

    fn parse(raw: S) !ContentRange {
        if (!std.mem.startsWith(u8, raw, "bytes ")) return error.InvalidContentRange;
        const dash = std.mem.indexOfScalarPos(u8, raw, 6, '-') orelse return error.InvalidContentRange;
        const slash = std.mem.indexOfScalarPos(u8, raw, dash + 1, '/') orelse return error.InvalidContentRange;
        const first = try number(raw[6..dash]);
        const last = try number(raw[dash + 1 .. slash]);
        const total = try number(raw[slash + 1 ..]);
        if (first > last or last >= total) return error.InvalidContentRange;
        return .{ .first = first, .last = last, .total = total };
    }
};

pub const Reply = struct {
    status: u16,
    content_range: ?ContentRange = null,
    /// Object size from a HEAD response.
    content_length: ?u64 = null,
    body: S = "",
    error_type: ?S = null,
    checksum: ?S = null,
    checksum_type: ?S = null,
    etag: ?S = null,
    request_id: ?S = null,
    extended_request_id: ?S = null,
    /// Lambda invocation headers.
    function_error: ?S = null,
    executed_version: ?S = null,
    log_result: ?S = null,
};

fn copyReply(a: Allocator, reply: Reply) !Reply {
    const body = try a.dupe(u8, reply.body);
    errdefer a.free(body);
    const error_type = if (reply.error_type) |v| try a.dupe(u8, v) else null;
    errdefer if (error_type) |v| a.free(v);
    const checksum = if (reply.checksum) |v| try a.dupe(u8, v) else null;
    errdefer if (checksum) |v| a.free(v);
    const checksum_type = if (reply.checksum_type) |v| try a.dupe(u8, v) else null;
    errdefer if (checksum_type) |v| a.free(v);
    const etag = if (reply.etag) |v| try a.dupe(u8, v) else null;
    errdefer if (etag) |v| a.free(v);
    const request_id = if (reply.request_id) |v| try a.dupe(u8, v) else null;
    errdefer if (request_id) |v| a.free(v);
    const extended_request_id = if (reply.extended_request_id) |v| try a.dupe(u8, v) else null;
    errdefer if (extended_request_id) |v| a.free(v);
    const function_error = if (reply.function_error) |v| try a.dupe(u8, v) else null;
    errdefer if (function_error) |v| a.free(v);
    const executed_version = if (reply.executed_version) |v| try a.dupe(u8, v) else null;
    errdefer if (executed_version) |v| a.free(v);
    const log_result = if (reply.log_result) |v| try a.dupe(u8, v) else null;
    return .{
        .status = reply.status,
        .body = body,
        .error_type = error_type,
        .checksum = checksum,
        .checksum_type = checksum_type,
        .etag = etag,
        .content_range = reply.content_range,
        .content_length = reply.content_length,
        .request_id = request_id,
        .extended_request_id = extended_request_id,
        .function_error = function_error,
        .executed_version = executed_version,
        .log_result = log_result,
    };
}

pub const AwsError = struct {
    status: u16,
    code: S,
    request_id: ?S,
    extended_request_id: ?S,
    attempts: usize,
    retryable: bool,
};

/// Retry configuration is copied into the client. Hook context must outlive it.
pub const RetryPolicy = struct {
    max_attempts: usize = 3,
    base_delay_ms: u64 = 200,
    max_delay_ms: u64 = 20_000,
    /// Bounds when retries may be scheduled; it does not cancel an in-flight attempt.
    max_elapsed_ms: u64 = 60_000,
    context: ?*anyopaque = null,
    now_ms: ?*const fn (?*anyopaque, Io) i64 = null,
    sleep_ms: ?*const fn (?*anyopaque, Io, u64) anyerror!void = null,
    random: ?*const fn (?*anyopaque, Io) u64 = null,

    pub fn now(p: RetryPolicy, io: Io) i64 {
        if (p.now_ms) |f| return f(p.context, io);
        return Io.Timestamp.now(io, .awake).toMilliseconds();
    }
    fn delay(p: RetryPolicy, io: Io, attempt: usize) u64 {
        const shift: u6 = @intCast(@min(attempt, 63));
        const ceiling = @min(p.max_delay_ms, if (p.base_delay_ms > (@as(u64, std.math.maxInt(u64)) >> shift)) std.math.maxInt(u64) else p.base_delay_ms << shift);
        if (ceiling == 0) return 0;
        const sample = p.randomValue(io);
        return sample % ceiling;
    }
    pub fn randomValue(p: RetryPolicy, io: Io) u64 {
        if (p.random) |f| return f(p.context, io);
        var bytes: [8]u8 = undefined;
        io.random(&bytes);
        return std.mem.readInt(u64, &bytes, .little);
    }
    pub fn sleep(p: RetryPolicy, io: Io, ms: u64) !void {
        if (p.sleep_ms) |f| return f(p.context, io, ms);
        return io.sleep(.fromMilliseconds(@intCast(@min(ms, std.math.maxInt(i64)))), .awake);
    }
};

/// Optional millisecond limits; null preserves the operation's existing attempt limit.
/// The total limit includes credential lookup, attempts and retry backoff.
pub const TimeoutPolicy = struct {
    attempt_ms: ?u64 = null,
    total_ms: ?u64 = null,

    fn attemptDuration(p: TimeoutPolicy, default_ms: u64) Io.Duration {
        return durationMs(p.attempt_ms orelse default_ms);
    }
};

fn durationMs(ms: u64) Io.Duration {
    return .fromMilliseconds(@intCast(@min(ms, std.math.maxInt(i64))));
}

fn retryTransport(err: anyerror) bool {
    return switch (err) {
        error.ConnectionResetByPeer, error.ConnectionRefused, error.ConnectionTimedOut, error.BrokenPipe, error.EndOfStream, error.HttpConnectionClosing, error.ReadFailed, error.WriteFailed, error.AwsTimeout => true,
        else => false,
    };
}

pub const Client = struct {
    pub const test_transport = fixture;
    region: S,
    http: std.http.Client,
    retry_policy: RetryPolicy = .{},
    timeout_policy: TimeoutPolicy = .{},
    provider: ?Provider = null,
    credentials: ?sig.Credentials = null,
    /// Sends every request here instead of to AWS, for example "http://localhost:4566".
    /// Set it before creating an S3 bucket or a share. Borrowed until deinit.
    endpoint: ?S = null,
    /// While `endpoint` is null, each service's endpoint comes from AWS_ENDPOINT_URL_<service>
    /// or AWS_ENDPOINT_URL here. Set it to null to ignore them. Borrowed until deinit.
    endpoint_env: ?*const std.process.Environ.Map = null,
    last_error: S = "",
    /// Error details remain valid until the next request or deinit.
    last_aws_error: ?AwsError = null,
    error_arena: ?std.heap.ArenaAllocator = null,
    test_port: if (fixture) u16 else void = if (fixture) 0 else {},
    /// Caps the attempts in progress across this client and its shares. Each idle
    /// permit admits one attempt. Set at least one before the first request.
    request_slots: Io.Semaphore = .{ .permits = 32 },
    /// The client whose connections, slots and key lock a share uses.
    owner: ?*Client = null,
    in_flight: std.atomic.Value(usize) = .init(0),
    key_lock: Io.Mutex = .init,
    /// Fingerprints of the keys last resolved for the owner and last used here.
    current_keys: ?[64]u8 = null,
    signed_keys: ?[64]u8 = null,

    /// Explicit settings override the supplied environment. Provider lookup is lazy.
    /// Keep borrowed strings, environment and chain alive and unchanged until deinit.
    pub fn initConfigured(gpa: Allocator, io: Io, options: @import("credentials.zig").Config) !Client {
        var client = try Client.init(gpa, io, try options.regionName());
        errdefer client.deinit();
        client.endpoint = options.endpoint;
        client.endpoint_env = options.env;
        client.credentials = try options.staticKeys();
        if (client.credentials == null) {
            const chain = options.chain orelse return error.MissingCredentials;
            client.provider = chain.provider();
        }
        return client;
    }

    /// Borrows region, credentials and endpoint from the process environment until deinit.
    /// No network, profile lookup or automatic credential refresh.
    pub fn initFromEnv(process: std.process.Init) !Client {
        return fromMap(process.gpa, process.io, process.environ_map);
    }
    fn fromMap(gpa: Allocator, io: Io, env: *const std.process.Environ.Map) !Client {
        const region_name = env.get("AWS_REGION") orelse env.get("AWS_DEFAULT_REGION") orelse return error.MissingRegion;
        var client = try Client.init(gpa, io, region_name);
        errdefer client.deinit();
        const keys = sig.Credentials{
            .access_key = env.get("AWS_ACCESS_KEY_ID") orelse return error.MissingCredentials,
            .secret = env.get("AWS_SECRET_ACCESS_KEY") orelse return error.MissingCredentials,
            .session_token = env.get("AWS_SESSION_TOKEN") orelse "",
        };
        try keys.validate();
        client.credentials = keys;
        client.endpoint_env = env;
        return client;
    }

    /// The host and optional port of an endpoint, as sent in the Host header.
    pub fn endpointHost(url: S) !S {
        const start: usize = if (std.mem.startsWith(u8, url, "https://")) 8 else if (std.mem.startsWith(u8, url, "http://")) 7 else return error.InvalidEndpoint;
        const host = trimSlash(url[start..]);
        if (host.len == 0) return error.InvalidEndpoint;
        for (host) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, ".-_:", ch) == null) return error.InvalidEndpoint;
        return host;
    }

    /// The custom endpoint for a service, named as in `Operation.serviceId`.
    pub fn endpointFor(c: *const Client, comptime id: S) ?S {
        return (@import("credentials.zig").Config{ .endpoint = c.endpoint, .env = c.endpoint_env }).serviceEndpointUrl(id);
    }

    /// Where requests for `host` go.
    pub fn origin(endpoint: ?S, a: Allocator, host: S) !S {
        if (endpoint) |url| return trimSlash(url);
        return fmt(a, "https://{s}", .{host});
    }

    fn trimSlash(url: S) S {
        return if (std.mem.endsWith(u8, url, "/")) url[0 .. url.len - 1] else url;
    }

    pub fn validateRegion(region: S) !void {
        if (region.len < 3 or region.len > 63 or !std.ascii.isLower(region[0]) or !std.ascii.isDigit(region[region.len - 1]))
            return error.InvalidRegion;
        for (region) |ch| if (!std.ascii.isLower(ch) and !std.ascii.isDigit(ch) and ch != '-') return error.InvalidRegion;
    }
    pub fn init(gpa: Allocator, io: Io, region: S) !Client {
        try validateRegion(region);
        return .{ .region = region, .http = .{ .allocator = gpa, .io = io } };
    }

    /// Returns a client for one concurrent task. It copies the settings, uses this
    /// client's connections, request slots and credential provider, and keeps its own
    /// error details. The allocator, provider context and retry hooks must be safe to
    /// use from several tasks. Do not move this client once it has been shared.
    pub fn share(c: *Client) Client {
        return .{
            .region = c.region,
            .http = .{ .allocator = c.http.allocator, .io = c.http.io },
            .retry_policy = c.retry_policy,
            .timeout_policy = c.timeout_policy,
            .provider = c.provider,
            .credentials = c.credentials,
            .endpoint = c.endpoint,
            .endpoint_env = c.endpoint_env,
            .test_port = c.test_port,
            .owner = c.root(),
        };
    }

    fn root(c: *Client) *Client {
        return c.owner orelse c;
    }

    /// Await or cancel every request first, including those made through shares.
    pub fn deinit(c: *Client) void {
        std.debug.assert(c.in_flight.load(.acquire) == 0);
        if (c.error_arena) |*arena| arena.deinit();
        c.http.deinit();
        c.* = undefined;
    }

    /// The provider owns the result. While shares are running, use `resolveOwned`.
    pub fn resolve(c: *Client, now: i64) !sig.Credentials {
        const credentials = c.credentials orelse blk: {
            const p = c.provider orelse return error.MissingCredentials;
            break :blk try p.resolve(p.context, c.http.io, now);
        };
        if (credentials.expiration_unix != 0 and credentials.expiration_unix <= now) return error.ExpiredCredentials;
        return credentials;
    }

    /// Resolves one caller at a time and copies the keys, so a refresh for another
    /// share cannot free them. Release the result with the same allocator.
    pub fn resolveOwned(c: *Client, a: Allocator, now: i64) !OwnedKeys {
        if (c.credentials != null) return OwnedKeys.copy(a, try c.resolve(now));
        const owner = c.root();
        try owner.key_lock.lock(c.http.io);
        defer owner.key_lock.unlock(c.http.io);
        const owned = try OwnedKeys.copy(a, try c.resolve(now));
        c.signed_keys = sig.sha256(owned.bytes);
        owner.current_keys = c.signed_keys;
        return owned;
    }

    /// Several requests can be rejected for the same expired keys. Only the first
    /// clears the provider, so the others do not discard its replacement.
    fn rejectKeys(c: *Client) !void {
        const p = c.provider orelse return;
        const invalidate = p.invalidate orelse return;
        const owner = c.root();
        try owner.key_lock.lock(c.http.io);
        defer owner.key_lock.unlock(c.http.io);
        const current = owner.current_keys orelse return;
        if (!eq(u8, &current, &(c.signed_keys orelse return))) return;
        owner.current_keys = null;
        invalidate(p.context);
    }

    pub fn json(c: *Client, a: Allocator, comptime op: Operation, input: anytype, comptime Output: type) !Output {
        if (comptime op.target() == null) @compileError("Expected an AWS JSON operation");
        return c.jsonAt(a, op, "/", input, Output);
    }

    pub fn jsonAt(c: *Client, a: Allocator, comptime op: Operation, path: S, input: anytype, comptime Output: type) !Output {
        if (comptime op.target() == null and !eq(u8, op.contentType() orelse "", "application/json")) @compileError("Expected a JSON operation");
        const body = try json_protocol.encode(a, input);
        const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .body = body });
        // SQS DeleteMessage and ChangeMessageVisibility can return HTTP 200 without a body.
        if (Output == void) return;
        return json_protocol.decode(Output, a, reply.body);
    }

    pub fn request(c: *Client, a: Allocator, comptime op: Operation, input: Input) !Reply {
        const in_flight = &c.root().in_flight;
        _ = in_flight.fetchAdd(1, .monotonic);
        defer _ = in_flight.fetchSub(1, .release);
        const total = c.timeout_policy.total_ms orelse return c.requestInner(a, op, input) catch |err| {
            if (err == error.Canceled) c.clearError();
            return err;
        };
        if (total == 0) {
            c.clearError();
            return error.AwsDeadlineExceeded;
        }
        var arena = std.heap.ArenaAllocator.init(c.http.allocator);
        defer arena.deinit();
        const deadline_at = Io.Clock.Timestamp.fromNow(c.http.io, .{ .raw = durationMs(total), .clock = .awake });
        const Runner = struct {
            fn run(client: *Client, alloc: Allocator, value: Input) anyerror!Reply {
                return client.requestInner(alloc, op, value);
            }
        };
        const reply = timed(Reply, c.http.io, Runner.run, .{ c, arena.allocator(), input }, deadline_at, error.AwsDeadlineExceeded) catch |err| {
            if (err == error.Canceled or err == error.AwsDeadlineExceeded) c.clearError();
            return err;
        };
        return copyReply(a, reply);
    }

    /// Opens a response that arrives as an event stream. `a` holds only temporary data.
    /// Release the result with `EventStream.deinit`. The client is busy until then.
    pub fn stream(c: *Client, a: Allocator, comptime op: Operation, input: Input) !*EventStream {
        comptime std.debug.assert(op.attempts() == 1); // A stream cannot be opened twice.
        const default_ms = attemptLimit(op);
        const s = try c.http.allocator.create(EventStream);
        s.* = .{
            .client = c,
            .wait_limit = c.timeout_policy.attemptDuration(default_ms),
            .deadline = if (c.timeout_policy.total_ms) |ms| .fromNow(c.http.io, .{ .raw = durationMs(ms), .clock = .awake }) else null,
        };
        _ = c.root().in_flight.fetchAdd(1, .monotonic);
        errdefer s.deinit();
        var opening = input;
        opening.stream = s;
        const reply = try c.request(a, op, opening);
        if (reply.request_id) |id| s.request_id = try c.http.allocator.dupe(u8, id);
        return s;
    }

    fn clearError(c: *Client) void {
        if (c.error_arena) |*arena| arena.deinit();
        c.error_arena = null;
        c.last_aws_error = null;
        c.last_error = "RequestFailed";
    }

    fn requestInner(c: *Client, a: Allocator, comptime op: Operation, raw: Input) !Reply {
        if (c.error_arena) |*arena| arena.deinit();
        c.error_arena = null;
        c.last_aws_error = null;
        c.last_error = "RequestFailed";
        const service = comptime op.service();
        const base = try op.host(a, c.region);
        const s3 = comptime eq(u8, service, "s3");
        var output_started = false;
        var input = raw;
        const endpoint = c.endpointFor(comptime op.serviceId());
        if (endpoint) |url| {
            input.host = try endpointHost(url);
            // A bucket name in the host would be lost here. `Bucket` puts it in the path.
            if (!eq(u8, raw.host, base) and !eq(u8, raw.host, input.host)) return error.InvalidEndpoint;
        } else {
            if (!eq(u8, input.host, base) and (!s3 or !std.mem.endsWith(u8, input.host, try std.mem.concat(a, u8, &.{ ".", base })))) return error.InvalidEndpoint;
            for (input.host) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '.' and ch != '-') return error.InvalidEndpoint;
        }
        if (!std.mem.startsWith(u8, input.path, "/") or std.mem.indexOfAny(u8, input.path, "?#\r\n") != null or std.mem.indexOfAny(u8, input.query, "#\r\n") != null) return error.InvalidTarget;
        const server = if (fixture and endpoint == null)
            try fmt(a, if (fixture_tls) "https://localhost:{d}" else "http://127.0.0.1:{d}", .{c.test_port})
        else
            try origin(endpoint, a, input.host);
        const url = try fmt(a, "{s}{s}{s}{s}", .{ server, input.path, if (input.query.len > 0) @as(S, "?") else "", input.query });
        // STS authenticates this action with the form token alone.
        if (comptime op == .AssumeRoleWithWebIdentity) {
            const options: std.http.Client.RequestOptions = .{
                .headers = .{ .host = .{ .override = input.host }, .content_type = .{ .override = op.contentType().? } },
                .redirect_behavior = .not_allowed,
            };
            const reply = try c.bounded(exchange, .{ c, a, std.http.Method.POST, try std.Uri.parse(url), options, input, @as(u16, 200), &output_started }, c.timeout_policy.attemptDuration(30_000), null);
            if (reply.status == 200) {
                c.last_error = "";
                return reply;
            }
            try c.recordError(reply, 1);
            return error.Aws;
        }
        var digest: [64]u8 = undefined;
        const hash = input.hash orelse blk: {
            digest = sig.sha256(input.body);
            break :blk &digest;
        };
        // No automatic replay of a write whose response may have been lost.
        const safe_attempts = comptime op.attempts();
        const attempts = if (safe_attempts == 1) 1 else @max(1, c.retry_policy.max_attempts);
        const started = c.retry_policy.now(c.http.io);
        for (0..attempts) |attempt| {
            c.last_aws_error = null;
            c.last_error = "RequestFailed";
            var attempt_arena = std.heap.ArenaAllocator.init(c.http.allocator);
            defer attempt_arena.deinit();
            const attempt_a = attempt_arena.allocator();
            const Signed = struct {
                fn run(client: *Client, alloc: Allocator, value: Input, digest_value: S, target_url: S, written: *bool) anyerror!Reply {
                    return client.signedExchange(alloc, op, value, digest_value, target_url, written);
                }
            };
            var reply = c.bounded(Signed.run, .{ c, attempt_a, input, hash, url, &output_started }, c.timeout_policy.attemptDuration(attemptLimit(op)), input.stream) catch |err| {
                if (output_started) return err;
                if (attempt + 1 == attempts or !retryTransport(err)) return err;
                if (!try c.retryWait(started, attempt)) return err;
                continue;
            };
            const expected = expectedStatus(op, input);
            // S3 answers 200 before it assembles the parts, so a failure can follow in the body.
            if (comptime op == .CompleteMultipartUpload) if (reply.status == 200 and try embeddedError(attempt_arena.allocator(), reply.body)) {
                reply.status = 500;
            };
            if (reply.status == expected) {
                c.last_aws_error = null;
                c.last_error = "";
                return copyReply(a, reply);
            }
            try c.recordError(reply, attempt + 1);
            if (c.credentials == null and (eq(u8, c.last_error, "ExpiredToken") or eq(u8, c.last_error, "ExpiredTokenException"))) {
                try c.rejectKeys();
                break;
            }
            if (attempt + 1 == attempts or !(reply.status == 429 or reply.status >= 500 or eq(u8, c.last_error, "ThrottlingException"))) break;
            if (!try c.retryWait(started, attempt)) break;
        }
        return error.Aws;
    }

    fn signedExchange(c: *Client, a: Allocator, comptime op: Operation, input: Input, hash: S, url: S, output_started: *bool) anyerror!Reply {
        const now = Io.Timestamp.now(c.http.io, .real).toSeconds();
        const owned = try c.resolveOwned(a, now);
        defer owned.release(a);
        const creds = owned.keys;
        const date = try sig.timestamp(now);
        const content_type = comptime op.contentType();
        var headers: std.ArrayList(Header) = .empty;
        try headers.appendSlice(a, &.{
            .{ .name = "host", .value = input.host },
            .{ .name = "x-amz-date", .value = &date },
            .{ .name = "x-amz-content-sha256", .value = hash },
        });
        if (creds.session_token.len != 0) try headers.append(a, .{ .name = "x-amz-security-token", .value = creds.session_token });
        if (content_type) |value| try headers.append(a, .{ .name = "content-type", .value = value });
        if (comptime op.target()) |target| try headers.append(a, .{ .name = "x-amz-target", .value = target });
        try headers.appendSlice(a, input.extra);
        const canonical = try canonicalPath(a, op, input.path);
        const auth = try sig.authorization(a, op.method(), canonical, input.query, headers.items, hash, &date, op.region(c.region), op.service(), creds);
        var extra: std.ArrayList(Header) = .empty;
        for (headers.items) |h| {
            if (!eq(u8, h.name, "host") and !eq(u8, h.name, "content-type")) try extra.append(a, h);
        }
        const options: std.http.Client.RequestOptions = .{
            .headers = .{ .host = .{ .override = input.host }, .authorization = .{ .override = auth }, .content_type = if (content_type) |value| .{ .override = value } else .omit, .accept_encoding = .omit },
            .extra_headers = extra.items,
            .redirect_behavior = .not_allowed,
        };
        return exchange(c, a, op.method(), try std.Uri.parse(url), options, input, expectedStatus(op, input), output_started);
    }

    fn retryWait(c: *Client, started: i64, attempt: usize) !bool {
        const p = c.retry_policy;
        const elapsed: u64 = @intCast(@max(0, p.now(c.http.io) -| started));
        if (elapsed >= p.max_elapsed_ms) return false;
        const delay_ms = p.delay(c.http.io, attempt);
        if (delay_ms > p.max_elapsed_ms - elapsed) return false;
        try p.sleep(c.http.io, delay_ms);
        const after: u64 = @intCast(@max(0, p.now(c.http.io) -| started));
        return after < p.max_elapsed_ms;
    }

    fn recordError(c: *Client, reply: Reply, attempts: usize) !void {
        c.last_aws_error = null;
        c.last_error = "RequestFailed";
        if (c.error_arena) |*arena| arena.deinit();
        c.error_arena = std.heap.ArenaAllocator.init(c.http.allocator);
        const a = c.error_arena.?.allocator();
        var scratch = std.heap.ArenaAllocator.init(c.http.allocator);
        defer scratch.deinit();
        const fields = try errorFields(scratch.allocator(), reply);
        const code = legacyCode(reply.status, fields.code);
        const raw = fields.code orelse code;
        var colon = std.mem.splitScalar(u8, raw, ':');
        var hash = std.mem.splitBackwardsScalar(u8, colon.first(), '#');
        const normalized = hash.first();
        const detail: AwsError = .{
            .status = reply.status,
            .code = try a.dupe(u8, normalized),
            .request_id = if (reply.request_id orelse fields.request_id) |id| try a.dupe(u8, id) else null,
            .extended_request_id = if (reply.extended_request_id orelse fields.extended_request_id) |id| try a.dupe(u8, id) else null,
            .attempts = attempts,
            .retryable = reply.status == 429 or reply.status >= 500 or eq(u8, code, "ThrottlingException"),
        };
        c.last_error = code;
        c.last_aws_error = detail;
    }

    fn bounded(c: *Client, comptime function: anytype, args: anytype, timeout: Io.Duration, opening: ?*EventStream) !Reply {
        if (timeout.nanoseconds <= 0) return error.AwsTimeout;
        // Waiting for a slot counts toward the total limit, not the attempt limit.
        const slots = &c.root().request_slots;
        try slots.wait(c.http.io);
        // An open stream keeps the slot, even if this attempt then fails, until it is closed.
        defer if (opening == null or !opening.?.open) slots.post(c.http.io);
        return timed(Reply, c.http.io, function, args, .fromNow(c.http.io, .{ .raw = timeout, .clock = .awake }), error.AwsTimeout);
    }

    /// Runs `function` until `deadline_at`, then cancels it and returns `late`. It has
    /// always finished when this returns. The caller keeps the time itself, because a
    /// timer task for every request would have to be canceled each time, which is slow.
    fn timed(comptime T: type, io: Io, comptime function: anytype, args: anytype, deadline_at: Io.Clock.Timestamp, late: anyerror) anyerror!T {
        const Task = struct {
            fn run(done: *Io.Event, task_io: Io, task_args: @TypeOf(args)) anyerror!T {
                defer done.set(task_io);
                return @call(.auto, function, task_args);
            }
        };
        var done: Io.Event = .unset;
        var task = try io.concurrent(Task.run, .{ &done, io, args });
        done.waitTimeout(io, .{ .deadline = deadline_at }) catch |err| {
            _ = task.cancel(io) catch {};
            return if (err == error.Timeout) late else err;
        };
        return task.await(io);
    }

    fn exchange(c: *Client, a: Allocator, method: std.http.Method, uri: std.Uri, opts: std.http.Client.RequestOptions, input: Input, expected: u16, output_started: *bool) anyerror!Reply {
        const http = &c.root().http;
        if (eq(u8, uri.scheme, "https")) try loadCertificates(http);
        var local: std.http.Client.Request = undefined;
        const req = if (input.stream) |s| &s.req else &local;
        req.* = try @import("metadata.zig").open(http, method, uri, opts);
        // An open stream closes its own request.
        defer if (input.stream == null or !input.stream.?.open) req.deinit();
        // std reuses a connection whose request was only partly sent, and drains unread replies.
        errdefer if (req.connection) |conn| {
            conn.closing = true;
        };
        if (input.file) |file| {
            const length = (try file.stat(c.http.io)).size;
            req.transfer_encoding = .{ .content_length = length };
            var buffer: [65536]u8 = undefined;
            var body = try req.sendBodyUnflushed(&.{});
            var offset: u64 = 0;
            while (offset < length) {
                const chunk = buffer[0..@min(length - offset, buffer.len)];
                if (try file.readPositionalAll(c.http.io, chunk, offset) != chunk.len) return error.FileChanged;
                try body.writer.writeAll(chunk);
                offset += chunk.len;
            }
            try body.end();
            if ((try file.stat(c.http.io)).size != length) return error.FileChanged;
        } else if (method.requestHasBody()) {
            req.transfer_encoding = .{ .content_length = input.body.len };
            var body = try req.sendBodyUnflushed(&.{});
            try body.writer.writeAll(input.body);
            try body.end();
        } else try req.sendBodiless();
        // BodyWriter.end flushes the TLS writer but can leave encrypted bytes
        // buffered in the underlying stream. Flush before awaiting the reply.
        if (method.requestHasBody()) try req.connection.?.flush();
        var response = try req.receiveHead(&.{});
        var reply: Reply = .{ .status = @backingInt(response.head.status) };
        if (expected == 206 and reply.status == 200) return error.RangeNotHonored;
        if (reply.status >= 300 or input.stream != null) {
            var it = response.head.iterateHeaders();
            while (it.next()) |h| {
                if (std.ascii.eqlIgnoreCase(h.name, "x-amzn-errortype")) {
                    reply.error_type = try a.dupe(u8, h.value);
                }
                if (std.ascii.eqlIgnoreCase(h.name, "x-amzn-requestid") or std.ascii.eqlIgnoreCase(h.name, "x-amz-request-id")) reply.request_id = try a.dupe(u8, h.value);
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-id-2")) reply.extended_request_id = try a.dupe(u8, h.value);
            }
        }
        if (method == .POST and reply.status == expected) {
            var it = response.head.iterateHeaders();
            while (it.next()) |h| {
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-function-error")) reply.function_error = try a.dupe(u8, h.value);
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-executed-version")) reply.executed_version = try a.dupe(u8, h.value);
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-log-result")) reply.log_result = try a.dupe(u8, h.value);
            }
        }
        if (method == .HEAD or (method == .GET and reply.status == expected)) {
            if (method == .HEAD) reply.content_length = response.head.content_length;
            var it = response.head.iterateHeaders();
            while (it.next()) |h| {
                if (std.ascii.eqlIgnoreCase(h.name, "etag")) reply.etag = try a.dupe(u8, h.value);
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-checksum-sha256")) reply.checksum = try a.dupe(u8, h.value);
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-checksum-type")) reply.checksum_type = try a.dupe(u8, h.value);
                if (expected == 206 and std.ascii.eqlIgnoreCase(h.name, "content-range")) {
                    if (reply.content_range != null) return error.InvalidContentRange;
                    reply.content_range = try ContentRange.parse(h.value);
                }
            }
            if (expected == 206 and reply.content_range == null) return error.InvalidContentRange;
        }
        if (method == .PUT and reply.status == expected) {
            var it = response.head.iterateHeaders();
            while (it.next()) |h| if (std.ascii.eqlIgnoreCase(h.name, "etag")) {
                reply.etag = try a.dupe(u8, h.value);
            };
        }
        if (method == .HEAD) {
            // HEAD has no response body.
        } else if (response.head.status == .no_content or response.head.status == .not_modified or response.head.status.class() == .informational) {
            // Zig 0.17.1 otherwise drains until EOF in Request.deinit when
            // S3 returns 204 without Content-Length on a persistent connection.
            req.response_content_length = 0;
            req.response_transfer_encoding = .none;
        } else if (input.stream != null and reply.status == expected) {
            const s = input.stream.?;
            s.body = response.reader(&s.buffer);
            s.open = true;
        } else {
            var buf: [8192]u8 = undefined;
            const declared = if (response.head.transfer_encoding == .none) response.head.content_length else null;
            const reader = response.reader(&buf);
            if (reply.status == expected) {
                if (input.response_writer) |writer| {
                    const count = try streamBody(reader, writer, input.response_limit, output_started);
                    if (declared) |length| if (count != length) return error.UnexpectedEndOfStream;
                } else {
                    reply.body = try reader.allocRemaining(a, .limited(@min(input.response_limit, std.math.maxInt(usize) - 1)));
                    if (declared) |length| if (reply.body.len != length) return error.UnexpectedEndOfStream;
                }
            } else {
                reply.body = try reader.allocRemaining(a, .limited(@min(input.error_limit, std.math.maxInt(usize) - 1)));
                if (declared) |length| if (reply.body.len != length) return error.UnexpectedEndOfStream;
            }
        }
        return reply;
    }
};

/// A successful response that arrives as events. It holds a connection and a request slot
/// until it ends, fails or is released, and stays at one address because std.http's body
/// reader points into the request.
pub const EventStream = struct {
    client: *Client,
    /// The longest wait for one event, and the end of the whole stream.
    wait_limit: Io.Duration,
    deadline: ?Io.Clock.Timestamp,
    /// Whether the stream owns `req` and a slot. Set by `exchange`.
    open: bool = false,
    req: std.http.Client.Request = undefined,
    body: *Io.Reader = undefined,
    buffer: [4096]u8 = undefined,
    message: std.ArrayList(u8) = .empty,
    request_id: ?S = null,
    ended: bool = false,
    failure: ?anyerror = null,

    pub const Event = struct { type: S, payload: S };

    /// Waits for the next event, which is valid until the following call. Returns null after
    /// a complete response. After an error, every later call returns the same error.
    pub fn next(s: *EventStream) anyerror!?Event {
        if (s.failure) |err| return err;
        if (s.ended) return null;
        const message = (s.receive() catch |err| return s.fail(err)) orelse {
            // Only HTTP framing shows that the connection was not cut off between two messages.
            if (s.req.reader.state != .ready) return s.fail(error.UnexpectedEndOfStream);
            s.ended = true;
            s.close();
            return null;
        };
        return s.event(message) catch |err| return s.fail(err);
    }

    /// Ends the stream with an error and gives the connection and slot back.
    pub fn fail(s: *EventStream, err: anyerror) anyerror {
        if (err != error.Aws) s.client.clearError();
        s.failure = err;
        s.close();
        return err;
    }

    /// Can be called at any time. An unfinished response is dropped, not read to its end.
    pub fn deinit(s: *EventStream) void {
        const gpa = s.client.http.allocator;
        s.close();
        s.message.deinit(gpa);
        if (s.request_id) |id| gpa.free(id);
        _ = s.client.root().in_flight.fetchSub(1, .release);
        gpa.destroy(s);
    }

    fn close(s: *EventStream) void {
        if (!s.open) return;
        s.open = false;
        // This reuses the connection only if the body was read to its end.
        s.req.deinit();
        s.client.root().request_slots.post(s.client.http.io);
    }

    fn receive(s: *EventStream) !?eventstream.Message {
        const io = s.client.http.io;
        var limit: Io.Clock.Timestamp = .fromNow(io, .{ .raw = s.wait_limit, .clock = .awake });
        var late: anyerror = error.AwsTimeout;
        if (s.deadline) |deadline| if (deadline.compare(.lt, limit)) {
            limit = deadline;
            late = error.AwsDeadlineExceeded;
            // Events that have already arrived must not extend the total limit.
            if (deadline.durationFromNow(io).raw.nanoseconds <= 0) return late;
        };
        return Client.timed(?eventstream.Message, io, read, .{s}, limit, late);
    }

    fn read(s: *EventStream) anyerror!?eventstream.Message {
        return eventstream.read(s.client.http.allocator, &s.message, s.body) catch |err| {
            if (err == error.ReadFailed) if (s.req.reader.body_err) |cause| if (cause == error.HttpChunkTruncated) return error.UnexpectedEndOfStream;
            return err;
        };
    }

    fn event(s: *EventStream, message: eventstream.Message) !Event {
        const kind = try message.string(":message-type") orelse return error.InvalidEventStream;
        if (eq(u8, kind, "event")) return .{
            .type = try message.string(":event-type") orelse return error.InvalidEventStream,
            .payload = message.payload,
        };
        var reply: Reply = .{ .status = 500, .request_id = s.request_id, .body = message.payload };
        const gpa = s.client.http.allocator;
        var name: []u8 = &.{};
        defer gpa.free(name);
        if (eq(u8, kind, "exception")) {
            name = try gpa.dupe(u8, try message.string(":exception-type") orelse "");
            // The header holds a member name such as throttlingException. The same error before
            // the stream starts is ThrottlingException.
            if (name.len > 0) name[0] = std.ascii.toUpper(name[0]);
            reply.status = exceptionStatus(name);
        } else if (eq(u8, kind, "error")) {
            name = try gpa.dupe(u8, try message.string(":error-code") orelse "");
        } else return error.InvalidEventStream;
        if (name.len > 0) reply.error_type = name;
        try s.client.recordError(reply, 1);
        return error.Aws;
    }
};

/// The status that AWS documents for an exception sent after HTTP 200. Others count as a server error.
fn exceptionStatus(name: S) u16 {
    const Known = enum(u16) {
        ValidationException = 400,
        ModelTimeoutException = 408,
        ModelStreamErrorException = 424,
        ThrottlingException = 429,
        InternalServerException = 500,
        ServiceUnavailableException = 503,
    };
    return if (std.meta.stringToEnum(Known, name)) |known| @backingInt(known) else 500;
}

/// std.http reads `now` without a lock once a request has set it, and every request
/// that finds it unset scans the system certificates. Set it once, under the lock.
fn loadCertificates(http: *std.http.Client) !void {
    if (std.http.Client.disable_tls) return;
    try http.ca_bundle_lock.lock(http.io);
    defer http.ca_bundle_lock.unlock(http.io);
    if (http.now != null) return;
    const now = Io.Timestamp.now(http.io, .real);
    http.ca_bundle.rescan(http.allocator, http.io, now) catch |err| switch (err) {
        error.Canceled => |e| return e,
        else => return error.CertificateBundleLoadFailure,
    };
    http.now = now;
}

/// Assembling a large upload can take S3 minutes. An abort is cleanup that the caller waits for.
fn attemptLimit(comptime op: Operation) u64 {
    if (op == .CompleteMultipartUpload) return 600_000;
    if (op == .AbortMultipartUpload) return 30_000;
    return if (comptime eq(u8, op.service(), "s3") or op.bedrock()) 130_000 else 30_000;
}

fn embeddedError(a: Allocator, body: S) !bool {
    const doc = @import("../protocol/xml.zig").parse(a, body) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    return eq(u8, doc.root.local, "Error");
}

fn expectedStatus(comptime op: Operation, input: Input) u16 {
    if (comptime op == .GetObject) {
        for (input.extra) |h| if (std.ascii.eqlIgnoreCase(h.name, "range")) return 206;
    }
    if (comptime op == .Invoke) {
        for (input.extra) |h| if (std.ascii.eqlIgnoreCase(h.name, "x-amz-invocation-type")) {
            if (eq(u8, h.value, "Event")) return 202;
            if (eq(u8, h.value, "DryRun")) return 204;
        };
    }
    return if (op == .DeleteObject or op == .AbortMultipartUpload or op == .TagResource or op == .UntagResource) 204 else 200;
}

fn streamBody(reader: *Io.Reader, writer: *Io.Writer, limit: usize, started: *bool) !usize {
    var buffer: [8192]u8 = undefined;
    var count: usize = 0;
    while (count < limit) {
        const chunk = buffer[0..@min(buffer.len, limit - count)];
        const n = try reader.readSliceShort(chunk);
        if (n == 0) break;
        started.* = true;
        try writer.writeAll(chunk[0..n]);
        count += n;
        if (n < chunk.len) break;
    }
    if (count == limit) {
        var probe: [1]u8 = undefined;
        if (try reader.readSliceShort(&probe) != 0) return error.StreamTooLong;
    }
    try writer.flush();
    return count;
}

fn canonicalPath(a: Allocator, comptime op: Operation, path: S) !S {
    if (comptime op.bedrock() or eq(u8, op.service(), "kafka") or eq(u8, op.service(), "lambda")) return sig.escape(a, path, true);
    return path;
}

fn findXml(element: *const @import("../protocol/xml.zig").Element, tag: S, a: Allocator) !?S {
    if (eq(u8, element.local, tag)) return try element.text(a);
    for (element.children) |node| switch (node) {
        .element => |child| if (try findXml(child, tag, a)) |value| return value,
        else => {},
    };
    return null;
}

const ErrorFields = struct { code: ?S = null, request_id: ?S = null, extended_request_id: ?S = null };

fn errorFields(a: Allocator, reply: Reply) !ErrorFields {
    var result: ErrorFields = .{ .code = reply.error_type };
    if (std.mem.startsWith(u8, std.mem.trimStart(u8, reply.body, " \t\r\n"), "<")) {
        const doc = @import("../protocol/xml.zig").parse(a, reply.body) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return result,
        };
        if (result.code == null) result.code = try findXml(doc.root, "Code", a);
        result.request_id = try findXml(doc.root, "RequestId", a) orelse try findXml(doc.root, "RequestID", a);
        result.extended_request_id = try findXml(doc.root, "HostId", a);
    } else {
        const Fields = struct { __type: ?S = null, code: ?S = null, Code: ?S = null, RequestId: ?S = null, RequestID: ?S = null };
        const e = json_protocol.decode(Fields, a, reply.body) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return result,
        };
        if (result.code == null) result.code = e.__type orelse e.code orelse e.Code;
        result.request_id = e.RequestId orelse e.RequestID;
    }
    return result;
}

fn errorCode(a: Allocator, reply: Reply) !S {
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    return legacyCode(reply.status, (try errorFields(arena.allocator(), reply)).code);
}

fn legacyCode(status: u16, raw: ?S) S {
    const fallback: S = switch (status) {
        403 => "Forbidden",
        404 => "NotFound",
        412 => "PreconditionFailed",
        429 => "TooManyRequests",
        500...599 => "ServiceFailure",
        else => "RequestRejected",
    };
    const code = raw orelse return fallback;
    // Only known codes may reach the process logs. Never echo messages or request data.
    const Known = enum {
        NoSuchTagSet,
        AccessDenied,
        AccessDeniedException,
        NotImplemented,
        QueueDoesNotExist,
        ReceiptHandleIsInvalid,
        InvalidMessageContents,
        MessageNotInflight,
        RequestThrottled,
        InvalidKeyId,
        ExpiredToken,
        ExpiredTokenException,
        ParameterNotFound,
        InvalidNextToken,
        InternalServerError,
        PreconditionFailed,
        BadDigest,
        InternalError,
        ThrottlingException,
        SlowDown,
        NoSuchKey,
        SignatureDoesNotMatch,
        ProvisionedThroughputExceededException,
        ConditionalCheckFailedException,
        ResourceNotFoundException,
        InvalidIdentityToken,
        InvalidClientTokenId,
        ValidationException,
        ModelErrorException,
        ModelTimeoutException,
        RequestChangedException,
        InvalidNextTokenException,
        ServiceUnavailableException,
    };
    var fields = std.mem.splitScalar(u8, code, ':');
    var parts = std.mem.splitBackwardsScalar(u8, fields.first(), '#');
    return @tagName(std.meta.stringToEnum(Known, parts.first()) orelse return fallback);
}

test "service errors expose static codes without the message or header detail" {
    try std.testing.expectEqualStrings("ModelErrorException", try errorCode(std.testing.allocator, .{
        .status = 424,
        .error_type = "example#ModelErrorException:private",
    }));
    try std.testing.expectEqualStrings("RequestRejected", try errorCode(std.testing.allocator, .{
        .status = 400,
        .error_type = "private",
        .body = "<Code>also-private</Code>",
    }));
}

test "Step Functions signs all state machine and execution requests as AWS JSON 1.0" {
    inline for ([_]Operation{ .CreateStateMachine, .DescribeStateMachine, .StartExecution, .DescribeExecution, .DeleteStateMachine }) |op| {
        try std.testing.expectEqualStrings("application/x-amz-json-1.0", op.contentType().?);
        try std.testing.expectEqualStrings("states", op.service());
        try std.testing.expectEqualStrings("AWSStepFunctions." ++ @tagName(op), op.target().?);
    }
}

test "SQS transport uses regional JSON targets and avoids replaying message operations" {
    inline for (.{ Operation.CreateQueue, Operation.DeleteQueue, Operation.GetQueueUrl, Operation.ListQueues, Operation.GetQueueAttributes, Operation.SendMessage, Operation.ReceiveMessage, Operation.ChangeMessageVisibility, Operation.DeleteMessage }) |op| {
        try std.testing.expectEqualStrings("AmazonSQS." ++ @tagName(op), op.target().?);
        try std.testing.expectEqualStrings("sqs", op.service());
        try std.testing.expectEqualStrings("application/x-amz-json-1.0", op.contentType().?);
        try std.testing.expectEqual(std.http.Method.POST, op.method());
    }
    inline for (.{ Operation.SendMessage, Operation.ReceiveMessage, Operation.ChangeMessageVisibility, Operation.DeleteMessage }) |op| {
        try std.testing.expectEqual(1, op.attempts());
    }
}

test "CloudFormation and AppStream select separate DescribeStacks protocols" {
    const op = Operation.CloudFormationDescribeStacks;
    try std.testing.expectEqualStrings("DescribeStacks", op.action());
    try std.testing.expectEqualStrings("cloudformation", op.service());
    try std.testing.expectEqualStrings("application/x-www-form-urlencoded", op.contentType().?);
    try std.testing.expect(op.target() == null);
    try std.testing.expectEqualStrings("PhotonAdminProxyService.DescribeStacks", Operation.DescribeStacks.target().?);
}
test "Lambda ARN paths escape percent signs again when signing" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    inline for ([_]Operation{ .GetFunctionConfiguration, .ListVersionsByFunction, .ListAliases, .GetAlias }) |op| {
        const canonical = try canonicalPath(arena.allocator(), op, "/functions/arn%3Aaws%3Alambda/aliases");
        try std.testing.expectEqualStrings("/functions/arn%253Aaws%253Alambda/aliases", canonical);
    }
}
test "CloudFront signs global inventory requests in Virginia" {
    inline for ([_]Operation{ .ListDistributions, .GetDistribution, .ListCachePolicies, .GetCachePolicy }) |op| {
        const host = try op.host(std.testing.allocator, "eu-west-1");
        defer std.testing.allocator.free(host);
        try std.testing.expectEqualStrings("cloudfront.amazonaws.com", host);
        try std.testing.expectEqualStrings("us-east-1", op.region("eu-west-1"));
        try std.testing.expectEqualStrings("cloudfront", op.service());
    }
}
test "Route 53 global requests sign in Virginia" {
    inline for ([_]Operation{ .ListHostedZones, .GetHostedZone, .ListResourceRecordSets }) |op| {
        const host = try op.host(std.testing.allocator, "ap-northeast-2");
        defer std.testing.allocator.free(host);
        try std.testing.expectEqualStrings("route53.amazonaws.com", host);
        try std.testing.expectEqualStrings("us-east-1", op.region("ap-northeast-2"));
        try std.testing.expectEqualStrings("route53", op.service());
    }
}
test "SES uses the email endpoint with ses signing" {
    const op = Operation.GetSendQuota;
    const host = try op.host(std.testing.allocator, "us-east-1");
    defer std.testing.allocator.free(host);
    try std.testing.expectEqualStrings("email.us-east-1.amazonaws.com", host);
    try std.testing.expectEqualStrings("ses", op.service());
    try std.testing.expectEqual(1, Operation.CreateTemplate.attempts());
}
test "ECR Public signing and endpoint are distinct from ECR" {
    inline for ([_]Operation{ .EcrPublicCreateRepository, .EcrPublicDescribeRepositories, .EcrPublicDescribeImages, .EcrPublicDeleteRepository }, [_]S{ "CreateRepository", "DescribeRepositories", "DescribeImages", "DeleteRepository" }) |op, action| {
        const host_name = try op.host(std.testing.allocator, "us-east-1");
        defer std.testing.allocator.free(host_name);
        try std.testing.expectEqualStrings("api.ecr-public.us-east-1.amazonaws.com", host_name);
        try std.testing.expectEqualStrings("ecr-public", op.service());
        try std.testing.expectEqualStrings("SpencerFrontendService." ++ action, op.target().?);
    }
}
test "ECR endpoint uses api prefix with ecr signing name" {
    inline for ([_]Operation{ .CreateRepository, .DescribeRepositories, .DeleteRepository, .ListImages }) |op| {
        const host_name = try op.host(std.testing.allocator, "us-west-2");
        defer std.testing.allocator.free(host_name);
        try std.testing.expectEqualStrings("api.ecr.us-west-2.amazonaws.com", host_name);
        try std.testing.expectEqualStrings("ecr", op.service());
    }
}

test "CodeCommit and ECR use distinct targets for repository operations" {
    try std.testing.expectEqualStrings("CodeCommit_20150413.CreateRepository", Operation.CodeCommitCreateRepository.target().?);
    try std.testing.expectEqualStrings("CodeCommit_20150413.DeleteRepository", Operation.CodeCommitDeleteRepository.target().?);
    try std.testing.expectEqualStrings("AmazonEC2ContainerRegistry_V20150921.CreateRepository", Operation.CreateRepository.target().?);
    try std.testing.expectEqualStrings("AmazonEC2ContainerRegistry_V20150921.DeleteRepository", Operation.DeleteRepository.target().?);
}

test "AppStream endpoint and signing name are distinct" {
    inline for ([_]Operation{ .CreateStack, .DescribeStacks, .UpdateStack, .DeleteStack }) |op| {
        const host_name = try op.host(std.testing.allocator, "us-west-2");
        defer std.testing.allocator.free(host_name);
        try std.testing.expectEqualStrings("appstream2.us-west-2.amazonaws.com", host_name);
        try std.testing.expectEqualStrings("appstream", op.service());
    }
}

test "Global Accelerator endpoint and Oregon signing region" {
    inline for ([_]Operation{ .CreateAccelerator, .DescribeAccelerator, .ListAccelerators, .DeleteAccelerator }) |op| {
        const host_name = try op.host(std.testing.allocator, "ap-northeast-2");
        defer std.testing.allocator.free(host_name);
        try std.testing.expectEqualStrings("globalaccelerator.amazonaws.com", host_name);
        try std.testing.expectEqualStrings("us-west-2", op.region("ap-northeast-2"));
    }
}

test "Budgets endpoint signs in Virginia" {
    inline for ([_]Operation{ .CreateBudget, .DescribeBudget, .DescribeBudgets, .DeleteBudget }) |op| {
        const host_name = try op.host(std.testing.allocator, "ap-northeast-2");
        defer std.testing.allocator.free(host_name);
        try std.testing.expectEqualStrings("budgets.amazonaws.com", host_name);
        try std.testing.expectEqualStrings("us-east-1", op.region("ap-northeast-2"));
    }
}

test "MSK signs the encoded configuration ARN" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings("/v1/configurations/arn%253Aaws%252Fdemo", try canonicalPath(arena.allocator(), .DescribeConfiguration, "/v1/configurations/arn%3Aaws%2Fdemo"));
}

test "Environment client checks configuration before requests" {
    const a = std.testing.allocator;
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try std.testing.expectError(error.MissingRegion, Client.fromMap(a, std.testing.io, &env));
    try env.put("AWS_DEFAULT_REGION", "us-east-1");
    try std.testing.expectError(error.MissingCredentials, Client.fromMap(a, std.testing.io, &env));
    try env.put("AWS_ACCESS_KEY_ID", "demo");
    try env.put("AWS_SECRET_ACCESS_KEY", "");
    try std.testing.expectError(error.InvalidCredentials, Client.fromMap(a, std.testing.io, &env));
    try env.put("AWS_SECRET_ACCESS_KEY", "fixture");
    {
        var fallback = try Client.fromMap(a, std.testing.io, &env);
        defer fallback.deinit();
        try std.testing.expectEqualStrings("us-east-1", fallback.region);
    }
    try env.put("AWS_REGION", "ap-northeast-2");
    try env.put("AWS_SESSION_TOKEN", "temporary");
    var client = try Client.fromMap(a, std.testing.io, &env);
    defer client.deinit();
    try std.testing.expectEqualStrings("ap-northeast-2", client.region);
    try std.testing.expectEqualStrings("temporary", (try client.resolve(0)).session_token);
}

test "Configured client stops before transport on provider failure" {
    const a = std.testing.allocator;
    var chain = @import("credentials.zig").Chain{ .providers = &.{} };
    var client = try Client.initConfigured(a, std.testing.io, .{ .region = "us-east-1", .chain = &chain });
    defer client.deinit();
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    try std.testing.expectError(error.MissingCredentials, client.request(arena.allocator(), .ListQueues, .{ .host = "sqs.us-east-1.amazonaws.com" }));
    try std.testing.expectError(error.MissingCredentials, Client.initConfigured(a, std.testing.io, .{ .region = "us-east-1" }));
    var configured = try Client.initConfigured(a, std.testing.io, .{ .region = "us-east-1", .chain = &chain, .credentials = .{ .access_key = "demo", .secret = "fixture" } });
    defer configured.deinit();
    try std.testing.expect(configured.provider == null);
}

test "AWS error details own request identifiers and record retryability" {
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    var id = [_]u8{ 'a', 'b', 'c' };
    try client.recordError(.{ .status = 503, .body = "<Code>SlowDown</Code>", .request_id = &id, .extended_request_id = "extended" }, 2);
    id[0] = 'z';
    const detail = client.last_aws_error.?;
    try std.testing.expectEqualStrings("SlowDown", detail.code);
    try std.testing.expectEqualStrings("abc", detail.request_id.?);
    try std.testing.expectEqualStrings("extended", detail.extended_request_id.?);
    try std.testing.expectEqual(@as(usize, 2), detail.attempts);
    try std.testing.expect(detail.retryable);
    try client.recordError(.{ .status = 400, .error_type = "unknown" }, 1);
    try std.testing.expectEqualStrings("unknown", client.last_aws_error.?.code);
    try std.testing.expectEqualStrings("RequestRejected", client.last_error);
    try client.recordError(.{ .status = 400, .body = "<e:Error xmlns:e=\"urn:test\"><e:Code>New&amp;Error</e:Code><e:RequestId>xml-id</e:RequestId><e:HostId>host-id</e:HostId></e:Error>" }, 1);
    try std.testing.expectEqualStrings("New&Error", client.last_aws_error.?.code);
    try std.testing.expectEqualStrings("xml-id", client.last_aws_error.?.request_id.?);
    try std.testing.expectEqualStrings("host-id", client.last_aws_error.?.extended_request_id.?);
    try client.recordError(.{ .status = 400, .body = "{\"__type\":\"ns#Custom\",\"RequestId\":\"json-id\"}" }, 1);
    try std.testing.expectEqualStrings("Custom", client.last_aws_error.?.code);
    try std.testing.expectEqualStrings("json-id", client.last_aws_error.?.request_id.?);
    try std.testing.expect(!client.last_aws_error.?.retryable);
}

test "JSON error code fields preserve known legacy values" {
    const a = std.testing.allocator;
    try std.testing.expectError(error.OutOfMemory, errorCode(std.testing.failing_allocator, .{ .status = 400, .body = "{\"code\":\"AccessDenied\"}" }));
    try std.testing.expectEqualStrings("ThrottlingException", try errorCode(a, .{ .status = 400, .body = "{\"code\":\"ThrottlingException\"}" }));
    try std.testing.expectEqualStrings("AccessDenied", try errorCode(a, .{ .status = 400, .body = "{\"Code\":\"AccessDenied\"}" }));
}

test "Streaming response honors byte limits and writer failures" {
    var buffer: [8]u8 = undefined;
    var writer: Io.Writer = .fixed(&buffer);
    var reader: Io.Reader = .fixed("abcd");
    var started = false;
    try std.testing.expectEqual(@as(usize, 4), try streamBody(&reader, &writer, 4, &started));
    try std.testing.expect(started);
    try std.testing.expectEqualStrings("abcd", writer.buffered());
    writer = .fixed(&buffer);
    reader = .fixed("abcd");
    started = false;
    try std.testing.expectError(error.StreamTooLong, streamBody(&reader, &writer, 3, &started));
    try std.testing.expectEqualStrings("abc", writer.buffered());
    var failing: Io.Writer = .failing;
    reader = .fixed("data");
    started = false;
    try std.testing.expectError(error.WriteFailed, streamBody(&reader, &failing, 8, &started));
    try std.testing.expect(started);
    reader = .fixed("");
    writer = .fixed(&buffer);
    started = false;
    try std.testing.expectEqual(@as(usize, 0), try streamBody(&reader, &writer, 0, &started));
    reader = .fixed("x");
    try std.testing.expectError(error.StreamTooLong, streamBody(&reader, &writer, 0, &started));
    try std.testing.expect(!started);
}

test "Timeout policy preserves defaults and honors overrides" {
    const defaults: TimeoutPolicy = .{};
    try std.testing.expectEqual(@as(i64, 30_000), defaults.attemptDuration(30_000).toMilliseconds());
    try std.testing.expectEqual(@as(i64, 130_000), defaults.attemptDuration(130_000).toMilliseconds());
    const configured: TimeoutPolicy = .{ .attempt_ms = 25 };
    try std.testing.expectEqual(@as(i64, 25), configured.attemptDuration(30_000).toMilliseconds());
    try std.testing.expectEqual(std.math.maxInt(i64), durationMs(std.math.maxInt(u64)).toMilliseconds());
}

test "S3 multipart requests have their own limits, status and embedded errors" {
    try std.testing.expectEqual(600_000, attemptLimit(.CompleteMultipartUpload));
    try std.testing.expectEqual(30_000, attemptLimit(.AbortMultipartUpload));
    try std.testing.expectEqual(130_000, attemptLimit(.UploadPart));
    try std.testing.expectEqual(130_000, attemptLimit(.InvokeModel));
    try std.testing.expectEqual(30_000, attemptLimit(.ListQueues));
    try std.testing.expectEqual(204, expectedStatus(.AbortMultipartUpload, .{ .host = "" }));
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expect(try embeddedError(a, "\n <?xml version=\"1.0\"?>\n<Error><Code>InternalError</Code></Error>"));
    try std.testing.expect(!try embeddedError(a, "<CompleteMultipartUploadResult><Key>Error</Key></CompleteMultipartUploadResult>"));
    try std.testing.expect(!try embeddedError(a, ""));
}

test "Retry response copies survive attempt cleanup" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var body = [_]u8{ 'd', 'a', 't', 'a' };
    var checksum = [_]u8{ 's', 'u', 'm' };
    const reply = try copyReply(arena.allocator(), .{ .status = 200, .body = &body, .checksum = &checksum });
    body[0] = 'x';
    checksum[0] = 'x';
    try std.testing.expectEqualStrings("data", reply.body);
    try std.testing.expectEqualStrings("sum", reply.checksum.?);
}

test "Lambda invocation types expect their own status" {
    inline for (.{ "RequestResponse", "Event", "DryRun" }, .{ 200, 202, 204 }) |kind, status| {
        const input: Input = .{ .host = "", .extra = &.{.{ .name = "x-amz-invocation-type", .value = kind }} };
        try std.testing.expectEqual(@as(u16, status), expectedStatus(.Invoke, input));
    }
    try std.testing.expectEqual(@as(u16, 200), expectedStatus(.Invoke, .{ .host = "" }));
}

test "Lambda function errors survive response copies" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var kind = [_]u8{ 'H', 'a', 'n', 'd', 'l', 'e', 'd' };
    const reply = try copyReply(arena.allocator(), .{ .status = 200, .function_error = &kind, .executed_version = "3", .log_result = "bG9n" });
    kind[0] = 'x';
    try std.testing.expectEqualStrings("Handled", reply.function_error orelse "");
    try std.testing.expectEqualStrings("3", reply.executed_version orelse "");
    try std.testing.expectEqualStrings("bG9n", reply.log_result orelse "");
}

test "Retry policy bounds backoff and recognizes transport failures" {
    const Hooks = struct {
        fn random(_: ?*anyopaque, _: Io) u64 {
            return 199;
        }
        fn now(_: ?*anyopaque, _: Io) i64 {
            return 100;
        }
        fn sleep(_: ?*anyopaque, _: Io, _: u64) anyerror!void {}
    };
    const policy: RetryPolicy = .{ .base_delay_ms = 100, .max_delay_ms = 150, .random = Hooks.random, .now_ms = Hooks.now, .sleep_ms = Hooks.sleep };
    try std.testing.expectEqual(@as(u64, 99), policy.delay(std.testing.io, 0));
    try std.testing.expectEqual(@as(u64, 49), policy.delay(std.testing.io, 1));
    try std.testing.expect(retryTransport(error.ConnectionResetByPeer));
    try std.testing.expect(retryTransport(error.ReadFailed));
    try std.testing.expect(retryTransport(error.WriteFailed));
    try std.testing.expect(!retryTransport(error.OutOfMemory));
    const large: RetryPolicy = .{ .base_delay_ms = std.math.maxInt(u64), .max_delay_ms = 100, .random = Hooks.random };
    try std.testing.expectEqual(@as(u64, 99), large.delay(std.testing.io, 30));
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    client.retry_policy = .{ .max_elapsed_ms = 50, .base_delay_ms = 100, .random = Hooks.random, .now_ms = Hooks.now, .sleep_ms = Hooks.sleep };
    try std.testing.expect(!try client.retryWait(0, 0));
    const Clock = struct {
        time: i64 = 0,
        sleeps: usize = 0,
        fn now(ctx: ?*anyopaque, _: Io) i64 {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            return self.time;
        }
        fn sleep(ctx: ?*anyopaque, _: Io, _: u64) anyerror!void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            self.sleeps += 1;
            self.time = 100;
        }
    };
    var clock: Clock = .{};
    client.retry_policy = .{ .max_elapsed_ms = 50, .base_delay_ms = 1, .context = &clock, .random = Hooks.random, .now_ms = Clock.now, .sleep_ms = Clock.sleep };
    try std.testing.expect(!try client.retryWait(0, 0));
    try std.testing.expectEqual(@as(usize, 1), clock.sleeps);
}

test "Event stream exceptions become errors with their details" {
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    var events: EventStream = .{ .client = &client, .wait_limit = .fromSeconds(1), .deadline = null, .request_id = "stream-id" };
    const exception = "\x0d:message-type\x07\x00\x09exception\x0f:exception-type\x07\x00";
    try std.testing.expectError(error.Aws, events.event(.{ .headers = exception ++ "\x13throttlingException", .payload = "{\"message\":\"secret\"}" }));
    try std.testing.expectEqualStrings("ThrottlingException", client.last_aws_error.?.code);
    try std.testing.expectEqualStrings("stream-id", client.last_aws_error.?.request_id.?);
    try std.testing.expectEqual(429, client.last_aws_error.?.status);
    try std.testing.expect(client.last_aws_error.?.retryable);
    try std.testing.expectError(error.Aws, events.event(.{ .headers = exception ++ "\x19modelStreamErrorException", .payload = "" }));
    try std.testing.expectEqual(424, client.last_aws_error.?.status);
    try std.testing.expectError(error.Aws, events.event(.{ .headers = exception ++ "\x0cnewException", .payload = "" }));
    try std.testing.expectEqual(500, client.last_aws_error.?.status);
    try std.testing.expectError(error.Aws, events.event(.{ .headers = "\x0d:message-type\x07\x00\x05error", .payload = "" }));
    try std.testing.expectEqualStrings("ServiceFailure", client.last_aws_error.?.code);
    const event = try events.event(.{ .headers = "\x0d:message-type\x07\x00\x05event\x0b:event-type\x07\x00\x03new", .payload = "{}" });
    try std.testing.expectEqualStrings("new", event.type);
    for ([_]S{ "", "\x0d:message-type\x07\x00\x05event", "\x0d:message-type\x07\x00\x03new" }) |headers|
        try std.testing.expectError(error.InvalidEventStream, events.event(.{ .headers = headers, .payload = "" }));
    try std.testing.expectEqual(error.ReadFailed, events.fail(error.ReadFailed));
    try std.testing.expectError(error.ReadFailed, events.next());
    try std.testing.expect(client.last_aws_error == null);
}

test "Shares keep separate error details and refer to the first client" {
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    client.timeout_policy.total_ms = 7;
    var first = client.share();
    defer first.deinit();
    var second = first.share();
    defer second.deinit();
    try std.testing.expect(second.owner == &client);
    try std.testing.expectEqual(@as(?u64, 7), second.timeout_policy.total_ms);
    try first.recordError(.{ .status = 400, .error_type = "First" }, 1);
    try second.recordError(.{ .status = 400, .error_type = "Second" }, 1);
    try std.testing.expectEqualStrings("First", first.last_aws_error.?.code);
    try std.testing.expectEqualStrings("Second", second.last_aws_error.?.code);
    try std.testing.expect(client.last_aws_error == null);
}

test "Time limits need one task and wait for canceled work" {
    const Work = struct {
        fn run(work_io: Io, delay_ms: i64, canceled: *bool) anyerror!u8 {
            if (delay_ms < 0) return error.Failed;
            work_io.sleep(.fromMilliseconds(delay_ms), .awake) catch |err| {
                canceled.* = true;
                return err;
            };
            return 7;
        }
        fn limited(delay_ms: i64, limit_ms: i64, canceled: *bool) !u8 {
            // A finished task can count toward the limit for a moment, so each call gets its own.
            var threaded: Io.Threaded = .init(std.heap.smp_allocator, .{ .concurrent_limit = .limited(1) });
            defer threaded.deinit();
            const work_io = threaded.io();
            return Client.timed(u8, work_io, run, .{ work_io, delay_ms, canceled }, .fromNow(work_io, .{ .raw = .fromMilliseconds(limit_ms), .clock = .awake }), error.AwsTimeout);
        }
    };
    var canceled = false;
    try std.testing.expectEqual(@as(u8, 7), try Work.limited(1, 30_000, &canceled));
    try std.testing.expectError(error.Failed, Work.limited(-1, 30_000, &canceled));
    try std.testing.expect(!canceled);
    try std.testing.expectError(error.AwsTimeout, Work.limited(30_000, 5, &canceled));
    try std.testing.expect(canceled);
}

test "Request headers and body leave in one write" {
    var threaded: Io.Threaded = .init(std.heap.smp_allocator, .{});
    defer threaded.deinit();
    const io = threaded.io();
    const address: Io.net.IpAddress = .{ .ip4 = .loopback(0) };
    var listener = try address.listen(io, .{});
    defer listener.deinit(io);
    const count = 3;
    const Peer = struct {
        fn run(server: *Io.net.Server, peer_io: Io) anyerror!void {
            const connection = try server.accept(peer_io);
            defer connection.close(peer_io);
            var bytes: [4096]u8 = undefined;
            var reader = connection.reader(peer_io, &bytes);
            var writer = connection.writer(peer_io, &.{});
            for (0..count) |_| {
                while (!std.mem.endsWith(u8, reader.interface.buffered(), "\r\n\r\nbody")) try reader.interface.fillMore();
                reader.interface.tossBuffered();
                try writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\n{}");
            }
        }
    };
    // Counts the writes of the client. The peer cannot: it can read two of them at once.
    const Writes = struct {
        var operate: @FieldType(Io.VTable, "operate") = undefined;
        var sent: usize = 0;
        fn counted(userdata: ?*anyopaque, operation: Io.Operation) Io.Cancelable!Io.Operation.Result {
            if (operation == .net_write) sent += 1;
            return operate(userdata, operation);
        }
    };
    Writes.operate = io.vtable.operate;
    Writes.sent = 0;
    var vtable = io.vtable.*;
    vtable.operate = Writes.counted;
    var peer = try io.concurrent(Peer.run, .{ &listener, io });
    defer _ = peer.cancel(io) catch {};
    var client = try Client.init(std.testing.allocator, .{ .userdata = io.userdata, .vtable = &vtable }, "us-east-1");
    defer client.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const uri = try std.Uri.parse(try fmt(a, "http://127.0.0.1:{d}/", .{listener.socket.address.getPort()}));
    var output_started = false;
    for (0..count) |_| {
        const reply = try client.exchange(a, .POST, uri, .{}, .{ .host = "", .body = "body" }, 200, &output_started);
        try std.testing.expectEqualStrings("{}", reply.body);
    }
    try peer.await(io);
    try std.testing.expectEqual(@as(usize, count), Writes.sent);
}

test "Connections send small writes at once" {
    if (@import("builtin").os.tag == .windows) return error.SkipZigTest;
    var threaded: Io.Threaded = .init(std.heap.smp_allocator, .{});
    defer threaded.deinit();
    const io = threaded.io();
    const address: Io.net.IpAddress = .{ .ip4 = .loopback(0) };
    var listener = try address.listen(io, .{});
    defer listener.deinit(io);
    const Peer = struct {
        fn run(server: *Io.net.Server, peer_io: Io) anyerror!void {
            const connection = try server.accept(peer_io);
            defer connection.close(peer_io);
            var bytes: [4096]u8 = undefined;
            var reader = connection.reader(peer_io, &bytes);
            while (!std.mem.endsWith(u8, reader.interface.buffered(), "\r\n\r\n")) try reader.interface.fillMore();
            var writer = connection.writer(peer_io, &.{});
            try writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\n{}");
        }
    };
    var peer = try io.concurrent(Peer.run, .{ &listener, io });
    defer _ = peer.cancel(io) catch {};
    var client = try Client.init(std.testing.allocator, io, "us-east-1");
    defer client.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const uri = try std.Uri.parse(try fmt(a, "http://127.0.0.1:{d}/", .{listener.socket.address.getPort()}));
    var output_started = false;
    _ = try client.exchange(a, .GET, uri, .{}, .{ .host = "" }, 200, &output_started);
    // The connection waits in the pool for the next request.
    const connection: *std.http.Client.Connection = @alignCast(@fieldParentPtr("pool_node", client.http.connection_pool.free.first.?));
    var on: c_int = 0;
    var size: std.posix.socklen_t = @sizeOf(c_int);
    const result = std.posix.system.getsockopt(connection.stream_reader.stream.socket.handle, std.posix.IPPROTO.TCP, std.posix.TCP.NODELAY, @ptrCast(&on), &size);
    try std.testing.expectEqual(.SUCCESS, std.posix.errno(result));
    try std.testing.expect(on != 0);
}

test "A custom endpoint receives signed requests with bucket names in the path" {
    var threaded: Io.Threaded = .init(std.heap.smp_allocator, .{});
    defer threaded.deinit();
    const io = threaded.io();
    const address: Io.net.IpAddress = .{ .ip4 = .loopback(0) };
    var listener = try address.listen(io, .{});
    defer listener.deinit(io);
    const Peer = struct {
        const count = 3;
        fn run(server: *Io.net.Server, peer_io: Io, seen: *[count][4096]u8) anyerror!void {
            const connection = try server.accept(peer_io);
            defer connection.close(peer_io);
            var bytes: [4096]u8 = undefined;
            var reader = connection.reader(peer_io, &bytes);
            var writer = connection.writer(peer_io, &.{});
            for (seen) |*copy| {
                while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
                const head = reader.interface.buffered();
                @memcpy(copy[0..head.len], head);
                reader.interface.tossBuffered();
                try writer.interface.writeAll("HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\n\r\n");
            }
        }
    };
    var seen: [Peer.count][4096]u8 = @splat(@splat(0));
    var peer = try io.concurrent(Peer.run, .{ &listener, io, &seen });
    defer _ = peer.cancel(io) catch {};
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const host = try fmt(a, "127.0.0.1:{d}", .{listener.socket.address.getPort()});
    var env = std.process.Environ.Map.init(a);
    try env.put("AWS_ENDPOINT_URL", try fmt(a, "http://{s}/", .{host}));
    var client = try Client.initConfigured(std.testing.allocator, io, .{ .env = &env, .region = "eu-west-1", .credentials = .{ .access_key = "demo", .secret = "fixture" } });
    defer client.deinit();
    var other = client.share();
    defer other.deinit();
    const Bucket = @import("../services/s3/bucket.zig").Bucket;
    const bucket = try Bucket.init(&other, a, "examplebucket");
    try std.testing.expectError(error.Aws, bucket.getObject(a, "a b"));
    try std.testing.expectError(error.Aws, client.request(a, .GetParameter, .{ .host = "ssm.eu-west-1.amazonaws.com", .body = "{}" }));
    try std.testing.expectError(error.Aws, client.request(a, .AssumeRoleWithWebIdentity, .{ .host = "sts.eu-west-1.amazonaws.com", .body = "x=y" }));
    try peer.await(io);
    for (&seen, [_]S{ "GET /examplebucket/a%20b HTTP/1.1\r\n", "POST / HTTP/1.1\r\n", "POST / HTTP/1.1\r\n" }) |*head, line| {
        try std.testing.expectStringStartsWith(head, line);
        try std.testing.expect(std.mem.indexOf(u8, head, try fmt(a, "\r\nhost: {s}\r\n", .{host})) != null);
    }
    try std.testing.expect(std.mem.indexOf(u8, &seen[0], "/eu-west-1/s3/aws4_request, SignedHeaders=host;") != null);
    try std.testing.expect(std.mem.indexOf(u8, &seen[1], "/eu-west-1/ssm/aws4_request, SignedHeaders=") != null);
    const link = try bucket.presignDownload(a, "k", .{ .expires_s = 60 });
    try std.testing.expectStringStartsWith(link, try fmt(a, "http://{s}/examplebucket/k?", .{host}));

    // A service's own variable comes before the general one, also in a share.
    try env.put("AWS_ENDPOINT_URL_S3", "http://s3.test:9000");
    try env.put("AWS_ENDPOINT_URL_SSM", "invalid");
    const separate = try Bucket.init(&other, a, "examplebucket");
    try std.testing.expectEqualStrings("s3.test:9000", separate.host);
    try std.testing.expectStringStartsWith(try separate.presignDownload(a, "k", .{ .expires_s = 60 }), "http://s3.test:9000/examplebucket/k?");
    try std.testing.expectError(error.InvalidEndpoint, client.request(a, .GetParameter, .{ .host = "ssm.eu-west-1.amazonaws.com" }));

    // The request would lose this bucket name.
    try std.testing.expectError(error.InvalidEndpoint, client.request(a, .GetObject, .{ .host = "examplebucket.s3.eu-west-1.amazonaws.com", .path = "/k" }));
    for ([_]S{ "", "localhost:4566", "ftp://localhost", "https://", "http://localhost/path", "http://user@localhost", "http://localhost?x", "http://localhost\r\n" }) |bad| {
        client.endpoint = bad;
        try std.testing.expectError(error.InvalidEndpoint, client.request(a, .GetParameter, .{ .host = "ssm.eu-west-1.amazonaws.com" }));
        try std.testing.expectError(error.InvalidEndpoint, Bucket.init(&client, a, "examplebucket"));
    }
}

test "Request slots cap attempts across shares and survive cancellation" {
    // The debug allocator behind std.testing.io can swallow a cancellation while it records a stack trace.
    var threaded: Io.Threaded = .init(std.heap.smp_allocator, .{});
    defer threaded.deinit();
    const io = threaded.io();
    const Probe = struct {
        active: std.atomic.Value(usize) = .init(0),
        peak: std.atomic.Value(usize) = .init(0),
        finished: std.atomic.Value(usize) = .init(0),
        fn attempt(self: *@This(), attempt_io: Io, delay: Io.Duration) anyerror!Reply {
            _ = self.peak.fetchMax(self.active.fetchAdd(1, .monotonic) + 1, .monotonic);
            defer _ = self.active.fetchSub(1, .monotonic);
            try attempt_io.sleep(delay, .awake);
            _ = self.finished.fetchAdd(1, .monotonic);
            return .{ .status = 200 };
        }
        fn run(self: *@This(), client: *Client, delay: Io.Duration) Io.Cancelable!void {
            var worker = client.share();
            defer worker.deinit();
            _ = worker.bounded(attempt, .{ self, client.http.io, delay }, .fromSeconds(30), null) catch |err| if (err == error.Canceled) return error.Canceled;
        }
    };
    var client = try Client.init(std.testing.allocator, io, "us-east-1");
    defer client.deinit();
    client.request_slots = .{ .permits = 2 };
    var probe: Probe = .{};
    var group: Io.Group = .init;
    defer group.cancel(io);
    for (0..8) |_| try group.concurrent(io, Probe.run, .{ &probe, &client, .fromMilliseconds(5) });
    try group.await(io);
    for (0..8) |_| try group.concurrent(io, Probe.run, .{ &probe, &client, .fromSeconds(5) });
    while (probe.active.load(.monotonic) < 2) try io.sleep(.fromMilliseconds(1), .awake);
    group.cancel(io);
    // An attempt that slept to its end missed its cancellation.
    try std.testing.expectEqual(@as(usize, 8), probe.finished.load(.monotonic));
    try std.testing.expectEqual(@as(usize, 2), probe.peak.load(.monotonic));
    try std.testing.expectEqual(@as(usize, 2), client.request_slots.permits);
}

test "Rejected keys clear the provider once and leave their replacement" {
    const Source = struct {
        calls: usize = 0,
        clears: usize = 0,
        key: [1]u8 = undefined,
        fn read(ctx: *anyopaque, _: Io, _: i64) anyerror!sig.Credentials {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            self.calls += 1;
            self.key[0] = 'A' + @as(u8, @intCast(self.clears));
            return .{ .access_key = &self.key, .secret = "fixture" };
        }
        fn clear(ctx: *anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            self.clears += 1;
        }
    };
    const a = std.testing.allocator;
    var source: Source = .{};
    var client = try Client.init(a, std.testing.io, "us-east-1");
    defer client.deinit();
    client.provider = .{ .context = &source, .resolve = Source.read, .invalidate = Source.clear };
    var workers = [_]Client{ client.share(), client.share(), client.share() };
    defer for (&workers) |*worker| worker.deinit();
    const old = try workers[0].resolveOwned(a, 0);
    defer old.release(a);
    for (workers[1..]) |*worker| (try worker.resolveOwned(a, 0)).release(a);
    try workers[0].rejectKeys();
    try workers[1].rejectKeys();
    (try workers[0].resolveOwned(a, 0)).release(a);
    try workers[2].rejectKeys();
    try std.testing.expectEqual(@as(usize, 1), source.clears);
    try std.testing.expectEqualStrings("A", old.keys.access_key);
    try workers[0].rejectKeys();
    try std.testing.expectEqual(@as(usize, 2), source.clears);
}

test "Certificates load once and keep a caller's clock" {
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    const chosen = Io.Timestamp.now(std.testing.io, .real).addDuration(.fromSeconds(-60));
    client.http.now = chosen;
    try loadCertificates(&client.http);
    try std.testing.expectEqual(chosen, client.http.now.?);
    client.http.now = null;
    try loadCertificates(&client.http);
    try std.testing.expect(client.http.now != null);
}
