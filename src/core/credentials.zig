const std = @import("std");
const Io = std.Io;
const S = []const u8;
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

/// A caller-owned source of temporary credentials. Keep the context alive for the client.
/// A client and its shares call it one at a time and copy the keys before the next call.
pub const Provider = struct {
    context: *anyopaque,
    resolve: *const fn (*anyopaque, Io, i64) anyerror!Credentials,
    invalidate: ?*const fn (*anyopaque) void = null,
};

/// Keep this chain, the providers and their contexts alive for the client and its shares.
/// Only MissingCredentials permits fallback. Other errors stop resolution.
pub const Chain = struct {
    providers: []const Provider,
    selected: ?Provider = null,
    pub fn provider(self: *Chain) Provider {
        return .{ .context = self, .resolve = resolve, .invalidate = invalidate };
    }
    fn resolve(ctx: *anyopaque, io: Io, now: i64) anyerror!Credentials {
        const self: *Chain = @ptrCast(@alignCast(ctx));
        self.selected = null;
        for (self.providers) |candidate| {
            const keys = candidate.resolve(candidate.context, io, now) catch |err| switch (err) {
                error.MissingCredentials => continue,
                else => return err,
            };
            try keys.validate();
            self.selected = candidate;
            return keys;
        }
        return error.MissingCredentials;
    }
    fn invalidate(ctx: *anyopaque) void {
        const self: *Chain = @ptrCast(@alignCast(ctx));
        const current = self.selected orelse return;
        self.selected = null;
        if (current.invalidate) |clear| clear(current.context);
    }
};
pub const Config = struct {
    region: ?S = null,
    credentials: ?Credentials = null,
    env: ?*const std.process.Environ.Map = null,
    chain: ?*Chain = null,
    /// See `Client.endpoint`.
    endpoint: ?S = null,

    /// AWS_ENDPOINT_URL applies unless an endpoint is given or AWS_IGNORE_CONFIGURED_ENDPOINT_URLS is true.
    pub fn endpointUrl(options: Config) ?S {
        return options.firstEndpoint(&.{"AWS_ENDPOINT_URL"});
    }
    /// Like `endpointUrl`, but AWS_ENDPOINT_URL_<id> comes before AWS_ENDPOINT_URL. The ID is AWS's, such as "S3" or "SECRETS_MANAGER".
    pub fn serviceEndpointUrl(options: Config, comptime id: S) ?S {
        return options.firstEndpoint(&.{ "AWS_ENDPOINT_URL_" ++ id, "AWS_ENDPOINT_URL" });
    }
    fn firstEndpoint(options: Config, variables: []const S) ?S {
        if (options.endpoint) |url| return url;
        const env = options.env orelse return null;
        if (env.get("AWS_IGNORE_CONFIGURED_ENDPOINT_URLS")) |ignore| if (std.ascii.eqlIgnoreCase(ignore, "true")) return null;
        for (variables) |name| if (env.get(name)) |url| if (url.len > 0) return url;
        return null;
    }

    pub fn regionName(options: Config) !S {
        if (options.region) |region| return region;
        const env = options.env orelse return error.MissingRegion;
        return env.get("AWS_REGION") orelse env.get("AWS_DEFAULT_REGION") orelse return error.MissingRegion;
    }
    pub fn staticKeys(options: Config) !?Credentials {
        if (options.credentials) |keys| {
            try keys.validate();
            return keys;
        }
        const env = options.env orelse return null;
        const id = env.get("AWS_ACCESS_KEY_ID");
        const secret = env.get("AWS_SECRET_ACCESS_KEY");
        const token = env.get("AWS_SESSION_TOKEN");
        if (id == null and secret == null and token == null) return null;
        const keys = Credentials{ .access_key = id orelse return error.InvalidCredentials, .secret = secret orelse return error.InvalidCredentials, .session_token = token orelse "" };
        try keys.validate();
        return keys;
    }
};
test "Provider chain advances only on absence and invalidates selected source" {
    const Fake = struct {
        calls: usize = 0,
        result: anyerror!Credentials = error.MissingCredentials,
        fn read(ctx: *anyopaque, _: Io, _: i64) anyerror!Credentials {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            self.calls += 1;
            return self.result;
        }
        fn clear(ctx: *anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            self.calls = 0;
        }
    };
    var first = Fake{};
    var second = Fake{ .result = .{ .access_key = "second", .secret = "fixture" } };
    var chain = Chain{ .providers = &.{ .{ .context = &first, .resolve = Fake.read, .invalidate = Fake.clear }, .{ .context = &second, .resolve = Fake.read, .invalidate = Fake.clear } } };
    const p = chain.provider();
    const keys = try p.resolve(p.context, std.testing.io, 0);
    try std.testing.expectEqualStrings("second", keys.access_key);
    p.invalidate.?(p.context);
    try std.testing.expect(first.calls == 1 and second.calls == 0);
    first.result = error.InvalidCredentials;
    try std.testing.expectError(error.InvalidCredentials, p.resolve(p.context, std.testing.io, 0));
    try std.testing.expect(second.calls == 0);
}
test "The endpoint comes from the option, then the environment unless it is ignored or empty" {
    var env = std.process.Environ.Map.init(std.testing.allocator);
    defer env.deinit();
    try std.testing.expect((Config{ .env = &env }).endpointUrl() == null);
    try env.put("AWS_ENDPOINT_URL", "http://localhost:4566");
    try std.testing.expectEqualStrings("http://localhost:4566", (Config{ .env = &env }).endpointUrl().?);
    try std.testing.expectEqualStrings("http://other", (Config{ .env = &env, .endpoint = "http://other" }).endpointUrl().?);
    try env.put("AWS_IGNORE_CONFIGURED_ENDPOINT_URLS", "True");
    try std.testing.expect((Config{ .env = &env }).endpointUrl() == null);
    try env.put("AWS_IGNORE_CONFIGURED_ENDPOINT_URLS", "false");
    try env.put("AWS_ENDPOINT_URL", "");
    try std.testing.expect((Config{ .env = &env }).endpointUrl() == null);
}
test "A service's endpoint variable comes before the general one and after the option" {
    var env = std.process.Environ.Map.init(std.testing.allocator);
    defer env.deinit();
    const options = Config{ .env = &env };
    try std.testing.expect(options.serviceEndpointUrl("S3") == null);
    try env.put("AWS_ENDPOINT_URL_S3", "http://s3");
    try std.testing.expectEqualStrings("http://s3", options.serviceEndpointUrl("S3").?);
    try std.testing.expect(options.serviceEndpointUrl("STS") == null);
    try env.put("AWS_ENDPOINT_URL", "http://all");
    try std.testing.expectEqualStrings("http://s3", options.serviceEndpointUrl("S3").?);
    try std.testing.expectEqualStrings("http://all", options.serviceEndpointUrl("STS").?);
    try std.testing.expectEqualStrings("http://code", (Config{ .env = &env, .endpoint = "http://code" }).serviceEndpointUrl("S3").?);
    try env.put("AWS_ENDPOINT_URL_S3", "");
    try std.testing.expectEqualStrings("http://all", options.serviceEndpointUrl("S3").?);
    try env.put("AWS_ENDPOINT_URL_S3", "http://s3");
    try env.put("AWS_IGNORE_CONFIGURED_ENDPOINT_URLS", "true");
    try std.testing.expect(options.serviceEndpointUrl("S3") == null);
}
test "Credential settings prioritize explicit keys and reject incomplete environment" {
    var env = std.process.Environ.Map.init(std.testing.allocator);
    defer env.deinit();
    var options = Config{ .env = &env };
    try std.testing.expect((try options.staticKeys()) == null);
    try env.put("AWS_ACCESS_KEY_ID", "env");
    try std.testing.expectError(error.InvalidCredentials, options.staticKeys());
    try env.put("AWS_SECRET_ACCESS_KEY", "fixture");
    try std.testing.expectEqualStrings("env", (try options.staticKeys()).?.access_key);
    options.credentials = .{ .access_key = "explicit", .secret = "fixture" };
    try std.testing.expectEqualStrings("explicit", (try options.staticKeys()).?.access_key);
}
