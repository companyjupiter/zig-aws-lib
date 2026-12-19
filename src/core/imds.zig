//! Explicit serial instance profile provider. Borrow env for the provider lifetime.
//! Returned credentials are borrowed until the next resolve or deinit.
const std = @import("std");
const auth = @import("credentials.zig");
const metadata = @import("metadata.zig");
const S = []const u8;
const Self = @This();
const origin = "http://169.254.169.254";
const roles = "/latest/meta-data/iam/security-credentials/";
const ttl = 21600;

env: *const std.process.Environ.Map,
arena: std.heap.ArenaAllocator,
session: ?S = null,
expires: i64 = 0,

pub fn init(a: std.mem.Allocator, env: *const std.process.Environ.Map) Self {
    return .{ .arena = .init(a), .env = env };
}
pub fn deinit(self: *Self) void {
    self.clear();
    self.arena.deinit();
}
fn clear(self: *Self) void {
    if (self.session) |value| self.arena.child_allocator.free(value);
    self.session = null;
}
pub fn provider(self: *Self) auth.Provider {
    return .{ .context = self, .resolve = resolve };
}
fn token(self: *Self, io: std.Io, now: i64) !S {
    if (self.session) |value| {
        if (now < self.expires) return value;
        self.clear();
    }
    const raw = try metadata.fetch(self.arena.allocator(), io, .{
        .origin = origin,
        .path = "/latest/api/token",
        .method = .PUT,
        .headers = &.{.{ .name = "X-aws-ec2-metadata-token-ttl-seconds", .value = std.fmt.comptimePrint("{d}", .{ttl}) }},
    });
    if (raw.len == 0 or raw.len > 4096) return error.InvalidMetadataToken;
    for (raw) |ch| if (ch < 33 or ch > 126) return error.InvalidMetadataToken;
    self.session = try self.arena.child_allocator.dupe(u8, raw);
    self.expires = now +| (ttl - 30);
    return self.session.?;
}
fn get(self: *Self, io: std.Io, path: S) !S {
    return metadata.fetch(self.arena.allocator(), io, .{
        .origin = origin,
        .path = path,
        .headers = &.{.{ .name = "X-aws-ec2-metadata-token", .value = self.session.? }},
    });
}
fn roleName(raw: S) !S {
    const name = std.mem.trimEnd(u8, raw, "\r\n");
    if (name.len == 0 or name.len > 64 or std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return error.InvalidMetadataRole;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "+=,.@_-", ch) == null) return error.InvalidMetadataRole;
    return name;
}
fn credentials(self: *Self, io: std.Io, now: i64) !auth.Credentials {
    const a = self.arena.allocator();
    const name = try roleName(try self.get(io, roles));
    const path = try std.mem.concat(a, u8, &.{ roles, name });
    return metadata.parse(a, try self.get(io, path), now);
}
fn resolve(ctx: *anyopaque, io: std.Io, now: i64) anyerror!auth.Credentials {
    const self: *Self = @ptrCast(@alignCast(ctx));
    _ = self.arena.reset(.free_all);
    if (std.ascii.eqlIgnoreCase(self.env.get("AWS_EC2_METADATA_DISABLED") orelse "", "true")) {
        self.clear();
        return error.MissingCredentials;
    }
    for (0..2) |_| {
        _ = try self.token(io, now);
        return self.credentials(io, now) catch |err| {
            if (err != error.MetadataUnauthorized) return err;
            self.clear();
            continue;
        };
    }
    return error.MetadataUnauthorized;
}

test "IMDS role path accepts one bounded name" {
    const t = std.testing;
    try t.expectEqualStrings("demo-1", try roleName("demo-1\n"));
    try t.expectError(error.InvalidMetadataRole, roleName("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"));
    try t.expectError(error.InvalidMetadataRole, roleName("../role"));
    try t.expectError(error.InvalidMetadataRole, roleName("one\ntwo"));
}
