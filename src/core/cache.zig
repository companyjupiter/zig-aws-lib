//! Share the cache across clients, each with its own Binding. A client and its
//! `Client.share` copies use one Binding.
//! The upstream source must not call back into this cache.
const std = @import("std");
const auth = @import("credentials.zig");
const Credentials = auth.Credentials;
const Provider = auth.Provider;
const A = std.mem.Allocator;
const Cache = @This();

io: std.Io,
allocator: A,
source: Provider,
refresh_seconds: u32 = 60,
mutex: std.Io.Mutex = .init,
current: ?Owned = null,
generation: u64 = 0,
refreshed_at: ?i64 = null,
failed_at: ?i64 = null,
failure: anyerror = error.MissingCredentials,

pub const Owned = struct {
    bytes: []u8,
    keys: Credentials,
    pub fn copy(a: A, keys: Credentials) !Owned {
        const bytes = try std.mem.concat(a, u8, &.{ keys.access_key, keys.secret, keys.session_token });
        const start = keys.access_key.len;
        const end = start + keys.secret.len;
        return .{ .bytes = bytes, .keys = .{ .access_key = bytes[0..start], .secret = bytes[start..end], .session_token = bytes[end..], .expiration_unix = keys.expiration_unix } };
    }
    pub fn release(self: Owned, a: A) void {
        std.crypto.secureZero(u8, self.bytes);
        a.free(self.bytes);
    }
};

/// Stop all callers and release bindings first.
pub fn deinit(self: *Cache) void {
    if (self.current) |entry| entry.release(self.allocator);
    self.* = undefined;
}
fn clear(self: *Cache) void {
    if (self.current) |entry| entry.release(self.allocator);
    self.current = null;
    self.failed_at = null;
    self.generation +%= 1;
    if (self.source.invalidate) |reset| reset(self.source.context);
}
pub fn invalidate(self: *Cache) void {
    self.mutex.lockUncancelable(self.io);
    defer self.mutex.unlock(self.io);
    self.clear();
}
fn fetch(self: *Cache, now: i64) !Owned {
    const keys = try self.source.resolve(self.source.context, self.io, now);
    try keys.validate();
    if (keys.expiration_unix != 0 and keys.expiration_unix <= now) return error.ExpiredCredentials;
    return Owned.copy(self.allocator, keys);
}
fn get(self: *Cache, now: i64) !Credentials {
    if (self.current) |entry| {
        const expiry = entry.keys.expiration_unix;
        if (expiry == 0 or (self.refreshed_at == now and expiry > now) or now < expiry -| self.refresh_seconds) return entry.keys;
    }
    if (self.failed_at == now) return self.failure;
    const replacement = self.fetch(now) catch |err| {
        if (err != error.Canceled and err != error.OutOfMemory) {
            self.failed_at = now;
            self.failure = err;
        }
        return err;
    };
    if (self.current) |entry| entry.release(self.allocator);
    self.current = replacement;
    self.refreshed_at = now;
    self.failed_at = null;
    self.generation +%= 1;
    return replacement.keys;
}
/// One binding per client and its shares. The returned strings remain valid until
/// the next resolve on this binding or binding.deinit, even after invalidation.
pub const Binding = struct {
    cache: *Cache,
    snapshot: ?Owned = null,
    version: ?u64 = null,

    pub fn provider(self: *Binding) Provider {
        return .{ .context = self, .resolve = resolve, .invalidate = reset };
    }
    pub fn deinit(self: *Binding) void {
        if (self.snapshot) |entry| entry.release(self.cache.allocator);
        self.* = undefined;
    }
    fn resolve(ctx: *anyopaque, _: std.Io, now: i64) anyerror!Credentials {
        const self: *Binding = @ptrCast(@alignCast(ctx));
        const cache = self.cache;
        try cache.mutex.lock(cache.io);
        defer cache.mutex.unlock(cache.io);
        const keys = try cache.get(now);
        if (self.version != cache.generation) {
            const fresh = try Owned.copy(cache.allocator, keys);
            if (self.snapshot) |old| old.release(cache.allocator);
            self.snapshot = fresh;
            self.version = cache.generation;
        }
        return self.snapshot.?.keys;
    }
    fn reset(ctx: *anyopaque) void {
        const self: *Binding = @ptrCast(@alignCast(ctx));
        const cache = self.cache;
        cache.mutex.lockUncancelable(cache.io);
        defer cache.mutex.unlock(cache.io);
        if (self.version == cache.generation) cache.clear();
    }
};

const Fake = struct {
    calls: usize = 0,
    fail: bool = false,
    expiry: i64 = 100,
    fn fetchKeys(ctx: *anyopaque, _: std.Io, _: i64) !Credentials {
        const fake: *Fake = @ptrCast(@alignCast(ctx));
        fake.calls += 1;
        if (fake.fail) return error.Unavailable;
        return .{ .access_key = if (fake.calls == 1) "first" else "next", .secret = "fixture", .session_token = "token", .expiration_unix = fake.expiry };
    }
    fn cache(fake: *Fake) Cache {
        return .{ .io = std.testing.io, .allocator = std.testing.allocator, .refresh_seconds = 10, .source = .{ .context = fake, .resolve = fetchKeys } };
    }
};
test "Cached credential refresh boundary suppresses failed retries and rejects expiry" {
    var fake = Fake{};
    var cache = fake.cache();
    defer cache.deinit();
    var binding = Binding{ .cache = &cache };
    defer binding.deinit();
    const p = binding.provider();
    _ = try p.resolve(p.context, cache.io, 1);
    _ = try p.resolve(p.context, cache.io, 89);
    try std.testing.expectEqual(1, fake.calls);
    fake.fail = true;
    for (0..2) |_| try std.testing.expectError(error.Unavailable, p.resolve(p.context, cache.io, 90));
    try std.testing.expectEqual(2, fake.calls);
    fake.fail = false;
    try std.testing.expectError(error.ExpiredCredentials, p.resolve(p.context, cache.io, 100));
    fake.expiry = 105;
    for (0..2) |_| _ = try p.resolve(p.context, cache.io, 101);
    try std.testing.expectEqual(4, fake.calls);
}
test "Parallel cache bindings preserve previous snapshots and ignore stale invalidation" {
    var fake = Fake{};
    var cache = fake.cache();
    defer cache.deinit();
    var first = Binding{ .cache = &cache };
    defer first.deinit();
    var second = Binding{ .cache = &cache };
    defer second.deinit();
    const p = first.provider();
    const q = second.provider();
    var future = try std.Io.concurrent(cache.io, Binding.resolve, .{ p.context, cache.io, 1 });
    const other = q.resolve(q.context, cache.io, 1);
    const held = try future.await(cache.io);
    _ = try other;
    try std.testing.expectEqual(1, fake.calls);
    q.invalidate.?(q.context);
    const fresh = try q.resolve(q.context, cache.io, 2);
    try std.testing.expectEqualStrings("next", fresh.access_key);
    try std.testing.expectEqualStrings("first", held.access_key);
    p.invalidate.?(p.context);
    _ = try q.resolve(q.context, cache.io, 3);
    try std.testing.expectEqual(2, fake.calls);
}
