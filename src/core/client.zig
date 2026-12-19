//! Serial, region-scoped AWS client. The caller owns each response arena.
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
const json_protocol = @import("../protocol/json.zig");

pub const Operation = @import("operations.zig").Operation;

pub const Input = struct {
    host: S,
    path: S = "/",
    query: S = "",
    body: S = "",
    file: ?Io.File = null,
    hash: ?S = null,
    extra: []const Header = &.{},
};

pub const Reply = struct {
    status: u16,
    body: S = "",
    error_type: ?S = null,
    checksum: ?S = null,
    checksum_type: ?S = null,
};

pub const Client = struct {
    pub const test_transport = fixture;
    region: S,
    http: std.http.Client,
    provider: ?Provider = null,
    credentials: ?sig.Credentials = null,
    last_error: S = "",
    test_port: if (fixture) u16 else void = if (fixture) 0 else {},

    /// Explicit settings override the supplied environment. Provider lookup is lazy.
    /// Keep borrowed strings, environment and chain alive and unchanged until deinit.
    pub fn initConfigured(gpa: Allocator, io: Io, options: @import("credentials.zig").Config) !Client {
        var client = try Client.init(gpa, io, try options.regionName());
        errdefer client.deinit();
        client.credentials = try options.staticKeys();
        if (client.credentials == null) {
            const chain = options.chain orelse return error.MissingCredentials;
            client.provider = chain.provider();
        }
        return client;
    }

    /// Borrows region and credentials from the process environment until deinit.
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
        return client;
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

    pub fn deinit(c: *Client) void {
        c.http.deinit();
        c.* = undefined;
    }

    pub fn resolve(c: *Client, now: i64) !sig.Credentials {
        const credentials = c.credentials orelse blk: {
            const p = c.provider orelse return error.MissingCredentials;
            break :blk try p.resolve(p.context, c.http.io, now);
        };
        if (credentials.expiration_unix != 0 and credentials.expiration_unix <= now) return error.ExpiredCredentials;
        return credentials;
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
        c.last_error = "RequestFailed";
        const service = comptime op.service();
        const content_type = comptime op.contentType();
        const base = try op.host(a, c.region);
        const s3 = comptime eq(u8, service, "s3");
        if (!eq(u8, input.host, base) and (!s3 or !std.mem.endsWith(u8, input.host, try std.mem.concat(a, u8, &.{ ".", base })))) return error.InvalidEndpoint;
        for (input.host) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '.' and ch != '-') return error.InvalidEndpoint;
        if (!std.mem.startsWith(u8, input.path, "/") or std.mem.indexOfAny(u8, input.path, "?#\r\n") != null or std.mem.indexOfAny(u8, input.query, "#\r\n") != null) return error.InvalidTarget;
        // STS authenticates this action with the form token alone.
        if (comptime op == .AssumeRoleWithWebIdentity) {
            const origin = if (fixture) try fmt(a, if (fixture_tls) "https://localhost:{d}/" else "http://127.0.0.1:{d}/", .{c.test_port}) else try fmt(a, "https://{s}/", .{base});
            const reply = try c.bounded(a, .POST, try std.Uri.parse(origin), .{
                .headers = .{ .host = .{ .override = base }, .content_type = .{ .override = op.contentType().? } },
                .redirect_behavior = .not_allowed,
            }, input, 30);
            if (reply.status == 200) return reply;
            c.last_error = try errorCode(a, reply);
            return error.Aws;
        }
        const now = Io.Timestamp.now(c.http.io, .real).toSeconds();
        const creds = try c.resolve(now);
        const date = try sig.timestamp(now);
        var digest: [64]u8 = undefined;
        const hash = input.hash orelse blk: {
            digest = sig.sha256(input.body);
            break :blk &digest;
        };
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
        // MSK configuration ARNs, Lambda and Bedrock require a second escape for signing.
        const canonical = try canonicalPath(a, op, input.path);
        const auth = try sig.authorization(a, op.method(), canonical, input.query, headers.items, hash, &date, op.region(c.region), service, creds);
        var extra: std.ArrayList(Header) = .empty;
        for (headers.items) |h| {
            if (!eq(u8, h.name, "host") and !eq(u8, h.name, "content-type")) try extra.append(a, h);
        }
        const origin = if (fixture)
            try fmt(a, if (fixture_tls) "https://localhost:{d}" else "http://127.0.0.1:{d}", .{c.test_port})
        else
            try fmt(a, "https://{s}", .{input.host});
        const url = try fmt(a, "{s}{s}{s}{s}", .{ origin, input.path, if (input.query.len > 0) @as(S, "?") else "", input.query });
        const options: std.http.Client.RequestOptions = .{
            .headers = .{ .host = .{ .override = input.host }, .authorization = .{ .override = auth }, .content_type = if (content_type) |value| .{ .override = value } else .omit, .accept_encoding = .omit },
            .extra_headers = extra.items,
            .redirect_behavior = .not_allowed,
        };
        // No automatic replay of a write whose response may have been lost.
        const attempts = comptime op.attempts();
        for (0..attempts) |attempt| {
            const reply = try c.bounded(a, op.method(), try std.Uri.parse(url), options, input, if (s3 or op.bedrock()) 130 else 30);
            const expected: u16 = if (op == .DeleteObject or op == .TagResource or op == .UntagResource) 204 else 200;
            if (reply.status == expected) return reply;
            c.last_error = try errorCode(a, reply);
            if (c.credentials == null and (eq(u8, c.last_error, "ExpiredToken") or eq(u8, c.last_error, "ExpiredTokenException"))) {
                if (c.provider) |p| if (p.invalidate) |invalidate| invalidate(p.context);
                break;
            }
            if (attempt + 1 == attempts or !(reply.status == 429 or reply.status >= 500 or eq(u8, c.last_error, "ThrottlingException"))) break;
            try c.http.io.sleep(.fromMilliseconds(@intCast(200 * (attempt + 1))), .awake);
        }
        return error.Aws;
    }

    fn bounded(c: *Client, a: Allocator, method: std.http.Method, uri: std.Uri, opts: std.http.Client.RequestOptions, input: Input, seconds: i64) !Reply {
        const Race = union(enum) { result: anyerror!Reply, deadline: void };
        var buf: [2]Race = undefined;
        var race = Io.Select(Race).init(c.http.io, &buf);
        defer race.cancelDiscard();
        try race.concurrent(.result, exchange, .{ c, a, method, uri, opts, input });
        try race.concurrent(.deadline, deadline, .{ c.http.io, seconds });
        return switch (try race.await()) {
            .result => |value| value,
            .deadline => error.AwsTimeout,
        };
    }

    fn deadline(io: Io, seconds: i64) void {
        io.sleep(.fromSeconds(seconds), .awake) catch {};
    }

    fn exchange(c: *Client, a: Allocator, method: std.http.Method, uri: std.Uri, opts: std.http.Client.RequestOptions, input: Input) anyerror!Reply {
        var req = try c.http.request(method, uri, opts);
        defer req.deinit();
        if (input.file) |file| {
            const length = (try file.stat(c.http.io)).size;
            req.transfer_encoding = .{ .content_length = length };
            var buffer: [65536]u8 = undefined;
            var body = try req.sendBody(&.{});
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
            var body = try req.sendBody(&.{});
            try body.writer.writeAll(input.body);
            try body.end();
        } else try req.sendBodiless();
        // BodyWriter.end flushes the TLS writer but can leave encrypted bytes
        // buffered in the underlying stream. Flush before awaiting the reply.
        if (method.requestHasBody()) try req.connection.?.flush();
        var response = try req.receiveHead(&.{});
        var reply: Reply = .{ .status = @backingInt(response.head.status) };
        if (reply.status >= 400) {
            var it = response.head.iterateHeaders();
            while (it.next()) |h| {
                if (std.ascii.eqlIgnoreCase(h.name, "x-amzn-errortype")) {
                    reply.error_type = try a.dupe(u8, h.value);
                    break;
                }
            }
        }
        if (method == .HEAD) {
            var it = response.head.iterateHeaders();
            while (it.next()) |h| {
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-checksum-sha256")) reply.checksum = try a.dupe(u8, h.value);
                if (std.ascii.eqlIgnoreCase(h.name, "x-amz-checksum-type")) reply.checksum_type = try a.dupe(u8, h.value);
            }
        } else if (response.head.status == .no_content or response.head.status == .not_modified or response.head.status.class() == .informational) {
            // Zig 0.17.1 otherwise drains until EOF in Request.deinit when
            // S3 returns 204 without Content-Length on a persistent connection.
            req.response_content_length = 0;
            req.response_transfer_encoding = .none;
        } else {
            var buf: [8192]u8 = undefined;
            reply.body = try response.reader(&buf).allocRemaining(a, .limited(8 * 1024 * 1024));
        }
        return reply;
    }
};

fn canonicalPath(a: Allocator, comptime op: Operation, path: S) !S {
    if (comptime op.bedrock() or eq(u8, op.service(), "kafka") or eq(u8, op.service(), "lambda")) return sig.escape(a, path, true);
    return path;
}

fn errorCode(a: Allocator, reply: Reply) !S {
    // last_error also serves as a map key after the per-request arena is gone.
    const fallback: S = switch (reply.status) {
        403 => "Forbidden",
        404 => "NotFound",
        412 => "PreconditionFailed",
        429 => "TooManyRequests",
        500...599 => "ServiceFailure",
        else => "RequestRejected",
    };
    const code = blk: {
        if (reply.error_type) |kind| break :blk kind;
        if (std.mem.indexOf(u8, reply.body, "<Code>")) |i| {
            const tail = reply.body[i + 6 ..];
            break :blk tail[0 .. std.mem.indexOf(u8, tail, "</Code>") orelse return fallback];
        }
        const e = json_protocol.decode(struct { __type: S }, a, reply.body) catch return fallback;
        break :blk e.__type;
    };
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
