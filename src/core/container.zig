//! Serial ECS/EKS source. The environment and directory are borrowed.
//! Keys remain valid until the next resolution or deinit.
const std = @import("std");
const auth = @import("credentials.zig");
const metadata = @import("metadata.zig");
const profile = @import("profile.zig");
const S = []const u8;
const Self = @This();
const ecs = "http://169.254.170.2";
env: *const std.process.Environ.Map,
/// Where the token file is read. The default is the current directory.
dir: std.Io.Dir = profile.current,
arena: std.heap.ArenaAllocator,

pub fn init(a: std.mem.Allocator, env: *const std.process.Environ.Map) Self {
    return .{ .arena = .init(a), .env = env };
}
pub fn deinit(self: *Self) void {
    self.arena.deinit();
}
pub fn provider(self: *Self) auth.Provider {
    return .{ .context = self, .resolve = resolve };
}
fn endpoint(self: *Self) !metadata.Request {
    var origin: S = ecs;
    const path = self.env.get("AWS_CONTAINER_CREDENTIALS_RELATIVE_URI") orelse blk: {
        const full = self.env.get("AWS_CONTAINER_CREDENTIALS_FULL_URI") orelse return error.MissingCredentials;
        if (full.len > 4096) return error.InvalidContainerUri;
        for ([_]S{ "http://169.254.170.23", ecs, "http://[fd00:ec2::23]" }) |allowed| {
            if (full.len > allowed.len and full[allowed.len] == '/' and std.mem.startsWith(u8, full, allowed)) {
                origin = allowed;
                break :blk full[allowed.len..];
            }
        }
        return error.InvalidContainerUri;
    };
    if (path.len == 0 or path.len > 4096 or path[0] != '/' or std.mem.startsWith(u8, path, "//")) return error.InvalidContainerUri;
    for (path) |ch| if (ch < 33 or ch > 126 or ch == '#' or ch == '\\') return error.InvalidContainerUri;
    return .{ .origin = origin, .path = path, .headers = &.{} };
}
fn token(self: *Self, io: std.Io) !?S {
    const raw = if (self.env.get("AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE")) |file|
        try profile.opened(self.dir).readFileAlloc(io, file, self.arena.allocator(), .limited(16384))
    else
        self.env.get("AWS_CONTAINER_AUTHORIZATION_TOKEN") orelse return null;
    const value = std.mem.trimEnd(u8, raw, "\r\n");
    if (value.len == 0 or raw.len > 16384) return error.InvalidContainerToken;
    for (value) |ch| if (ch < 32 or ch > 126) return error.InvalidContainerToken;
    return value;
}
fn resolve(ctx: *anyopaque, io: std.Io, now: i64) anyerror!auth.Credentials {
    const self: *Self = @ptrCast(@alignCast(ctx));
    _ = self.arena.reset(.free_all);
    const a = self.arena.allocator();
    var request = try self.endpoint();
    var headers: [1]std.http.Header = undefined;
    if (try self.token(io)) |value| {
        headers[0] = .{ .name = "Authorization", .value = value };
        request.headers = &headers;
    }
    return metadata.parse(a, try metadata.fetch(a, io, request), now);
}

test "Container endpoints reject authority confusion and prefer relative paths" {
    const t = std.testing;
    var env = std.process.Environ.Map.init(t.allocator);
    defer env.deinit();
    var self = init(t.allocator, &env);
    defer self.deinit();
    for ([_]S{ "http://169.254.170.23.evil/path", "http://169.254.170.23@evil/x", "http://169.254.169.254/latest", "http://169.254.170.23//evil", "http://169.254.170.23/\r\n" }) |url| {
        try env.put("AWS_CONTAINER_CREDENTIALS_FULL_URI", url);
        try t.expectError(error.InvalidContainerUri, self.endpoint());
    }
    try env.put("AWS_CONTAINER_CREDENTIALS_RELATIVE_URI", "/v2/keys");
    try t.expectEqualStrings(ecs, (try self.endpoint()).origin);
}
test "Container token reload and header validation" {
    const t = std.testing;
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var env = std.process.Environ.Map.init(t.allocator);
    defer env.deinit();
    try env.put("AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE", "key");
    var self = init(t.allocator, &env);
    self.dir = tmp.dir;
    defer self.deinit();
    for ([_]S{ "first", "second" }) |v| {
        try tmp.dir.writeFile(t.io, .{ .sub_path = "key", .data = v });
        try t.expectEqualStrings(v, (try self.token(t.io)).?);
    }
    // Without `dir`, the path starts at the current directory.
    self.dir = profile.current;
    var buffer: [64]u8 = undefined;
    try env.put("AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE", try std.fmt.bufPrint(&buffer, ".zig-cache/tmp/{s}/key", .{tmp.sub_path}));
    try t.expectEqualStrings("second", (try self.token(t.io)).?);
    try tmp.dir.writeFile(t.io, .{ .sub_path = "key", .data = "bad\nheader" });
    try t.expectError(error.InvalidContainerToken, self.token(t.io));
}
