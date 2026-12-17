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
pub const Provider = struct {
    context: *anyopaque,
    resolve: *const fn (*anyopaque, Io, i64) anyerror!Credentials,
    invalidate: ?*const fn (*anyopaque) void = null,
};
