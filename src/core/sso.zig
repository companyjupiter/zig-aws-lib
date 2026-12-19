//! Serial Identity Center source. Borrow options until deinit. Returned keys
//! expire at the next resolution or deinit. Never overwrite the CLI cache.
const std = @import("std");
const profile = @import("profile.zig");
const auth = @import("credentials.zig");
const http = @import("metadata.zig");
const sts = @import("../services/sts/root.zig");
const S = []const u8;
const Self = @This();
const fmt = std.fmt.allocPrint;
const Arena = std.heap.ArenaAllocator;
const Cache = struct {
    accessToken: S,
    expiresAt: S,
    refreshToken: ?S = null,
    clientId: ?S = null,
    clientSecret: ?S = null,
    registrationExpiresAt: ?S = null,
    region: ?S = null,
    startUrl: ?S = null,
};
const Session = struct {
    fingerprint: [64]u8,
    region: S,
    key: S,
    access: S,
    refresh: S,
    expires: i64,
};
options: profile.Options,
arena: Arena,
storage: Arena,
session: ?Session = null,

pub fn init(a: std.mem.Allocator, options: profile.Options) Self {
    return .{ .arena = .init(a), .storage = .init(a), .options = options };
}
pub fn deinit(self: *Self) void {
    self.storage.deinit();
    self.arena.deinit();
}
pub fn provider(self: *Self) auth.Provider {
    return .{ .context = self, .resolve = resolve };
}
fn expiry(a: std.mem.Allocator, value: S) !i64 {
    return sts.expiration(if (std.mem.endsWith(u8, value, "UTC")) try std.mem.concat(a, u8, &.{ value[0 .. value.len - 3], "Z" }) else value);
}
fn endpoint(a: std.mem.Allocator, region: S, comptime service: S) !S {
    const suffix = if (std.mem.startsWith(u8, region, "cn-")) "amazonaws.com.cn" else "amazonaws.com";
    return fmt(a, "https://" ++ service ++ ".{s}.{s}", .{ region, suffix });
}
fn refresh(self: *Self, io: std.Io, now: i64, region: S, key: S, hash: [64]u8, c: Cache) !S {
    const a = self.arena.allocator();
    const previous = if (self.session) |prior| blk: {
        if (!std.mem.eql(u8, &prior.fingerprint, &hash) or !std.mem.eql(u8, prior.region, region) or !std.mem.eql(u8, prior.key, key)) break :blk null;
        if (prior.expires > now) return prior.access;
        break :blk prior.refresh;
    } else null;
    if (try expiry(a, c.registrationExpiresAt orelse return error.SsoLoginRequired) <= now) return error.SsoLoginRequired;
    const rt = previous orelse c.refreshToken orelse return error.SsoLoginRequired;
    const payload = try std.json.Stringify.valueAlloc(a, .{
        .clientId = c.clientId orelse return error.SsoLoginRequired,
        .clientSecret = c.clientSecret orelse return error.SsoLoginRequired,
        .refreshToken = rt,
        .grantType = "refresh_token",
    }, .{});
    const raw = http.fetch(a, io, .{ .origin = try endpoint(a, region, "oidc"), .path = "/token", .method = .POST, .body = payload, .headers = &.{.{ .name = "Content-Type", .value = "application/json" }} }) catch |err| switch (err) {
        error.SsoLoginRequired, error.MetadataUnauthorized => return error.SsoLoginRequired,
        error.Canceled, error.OutOfMemory => return err,
        else => return error.SsoRefreshFailed,
    };
    const Reply = struct { accessToken: S, expiresIn: u32, refreshToken: ?S = null };
    const reply = std.json.parseFromSliceLeaky(Reply, a, raw, .{ .ignore_unknown_fields = true }) catch return error.SsoRefreshFailed;
    if (reply.expiresIn == 0 or reply.accessToken.len == 0) return error.SsoRefreshFailed;
    var next = Arena.init(self.storage.child_allocator);
    errdefer next.deinit();
    const b = next.allocator();
    self.session = .{ .fingerprint = hash, .region = try b.dupe(u8, region), .key = try b.dupe(u8, key), .access = try b.dupe(u8, reply.accessToken), .refresh = try b.dupe(u8, reply.refreshToken orelse rt), .expires = now +| reply.expiresIn };
    self.storage.deinit();
    self.storage = next;
    return self.session.?.access;
}
fn resolve(ctx: *anyopaque, io: std.Io, now: i64) anyerror!auth.Credentials {
    const self: *Self = @ptrCast(@alignCast(ctx));
    _ = self.arena.reset(.free_all);
    const a = self.arena.allocator();
    const o = self.options;
    const home = o.env.get("HOME") orelse o.env.get("USERPROFILE") orelse return error.MissingCredentials;
    const name = o.name orelse o.env.get("AWS_PROFILE") orelse "default";
    const config = try profile.read(a, io, o.dir, o.config_path orelse o.env.get("AWS_CONFIG_FILE"), home, "config");
    const section = if (std.mem.eql(u8, name, "default")) name else try fmt(a, "profile {s}", .{name});
    const p = try profile.parseSection(a, config, section, true);
    if (p.sso_session == null and p.sso_start_url == null) return error.MissingCredentials;
    const account = p.sso_account_id orelse return error.InvalidProfile;
    if (account.len != 12) return error.InvalidProfile;
    for (account) |ch| if (!std.ascii.isDigit(ch)) return error.InvalidProfile;
    const role = p.sso_role_name orelse return error.InvalidProfile;
    if (role.len == 0) return error.InvalidProfile;
    const settings = if (p.sso_session) |session| try profile.parseSection(a, config, try fmt(a, "sso-session {s}", .{session}), true) else p;
    const region = settings.sso_region orelse return error.InvalidProfile;
    try @import("client.zig").Client.validateRegion(region);
    const url = settings.sso_start_url orelse return error.InvalidProfile;
    const key = p.sso_session orelse url;
    if (key.len == 0 or url.len == 0) return error.InvalidProfile;
    var digest: [20]u8 = undefined;
    std.crypto.hash.Sha1.hash(key, &digest, .{});
    const file = try fmt(a, "sso/cache/{s}.json", .{std.fmt.bytesToHex(digest, .lower)});
    const bytes = try profile.read(a, io, o.dir, null, home, file);
    if (bytes.len == 0) return error.SsoLoginRequired;
    const c = try std.json.parseFromSliceLeaky(Cache, a, bytes, .{ .ignore_unknown_fields = true });
    if (c.region) |r| if (!std.mem.eql(u8, r, region)) return error.SsoLoginRequired;
    if (c.startUrl) |u| if (!std.mem.eql(u8, u, url)) return error.SsoLoginRequired;
    const sig = @import("sigv4.zig");
    const access = if (try expiry(a, c.expiresAt) > now) c.accessToken else if (p.sso_session != null) try self.refresh(io, now, region, key, sig.sha256(bytes), c) else return error.SsoLoginRequired;
    if (access.len == 0 or access.len > 16384) return error.SsoLoginRequired;
    for (access) |ch| if (ch < 33 or ch > 126) return error.SsoLoginRequired;
    const path = try fmt(a, "/federation/credentials?account_id={s}&role_name={s}", .{ account, try sig.escape(a, role, false) });
    const raw = http.fetch(a, io, .{ .origin = try endpoint(a, region, "portal.sso"), .path = path, .headers = &.{.{ .name = "x-amz-sso_bearer_token", .value = access }} }) catch |err| switch (err) {
        error.MetadataUnauthorized => return error.SsoLoginRequired,
        else => return err,
    };
    const Reply = struct { roleCredentials: struct { accessKeyId: S, secretAccessKey: S, sessionToken: S, expiration: i64 } };
    const keys = (try std.json.parseFromSliceLeaky(Reply, a, raw, .{ .ignore_unknown_fields = true })).roleCredentials;
    const creds = auth.Credentials{ .access_key = keys.accessKeyId, .secret = keys.secretAccessKey, .session_token = keys.sessionToken, .expiration_unix = @divFloor(keys.expiration, 1000) };
    try creds.validate();
    if (creds.session_token.len == 0) return error.InvalidCredentials;
    if (creds.expiration_unix <= now) return error.ExpiredCredentials;
    return creds;
}

test "SSO cache accepts UTC and Z timestamps" {
    var arena = Arena.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqual(try expiry(a, "2026-01-01T00:00:00Z"), try expiry(a, "2026-01-01T00:00:00UTC"));
}
