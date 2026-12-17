//! RDS PostgreSQL/MySQL and ElastiCache IAM auth tokens.
//! Write into caller buffers for database drivers that cannot allocate here.
//! Source: zig-aws-lib, AWS IAM database and cache authentication.
const std = @import("std");
const sig = @import("../../core/sigv4.zig");
const S = []const u8;
pub const Error = error{ BadParams, NoSpace };

pub const Login = struct {
    credentials: sig.Credentials,
    region: S,
    user: S,
    date: S,
};

pub fn rds(out: []u8, host: S, port: u16, login: Login) Error!S {
    if (port == 0 or !validHost(host)) return error.BadParams;
    var buf: [260]u8 = undefined;
    const authority = std.fmt.bufPrint(&buf, "{s}:{d}", .{ host, port }) catch return error.BadParams;
    return token(.rds, out, authority, login);
}

pub fn elastiCache(out: []u8, replication_group_id: S, login: Login) Error!S {
    if (!validHost(replication_group_id) or std.mem.indexOfScalar(u8, replication_group_id, '.') != null) return error.BadParams;
    return token(.cache, out, replication_group_id, login);
}

pub fn elastiCacheServerless(out: []u8, cache_name: S, login: Login) Error!S {
    if (!validHost(cache_name) or std.mem.indexOfScalar(u8, cache_name, '.') != null) return error.BadParams;
    return token(.serverless, out, cache_name, login);
}

fn validHost(s: S) bool {
    if (s.len == 0 or s.len > 253) return false;
    for (s) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '.') return false;
    return true;
}

const Target = enum { rds, cache, serverless };
fn token(comptime target: Target, out: []u8, host: S, login: Login) Error!S {
    const service = if (target == .rds) "rds-db" else "elasticache";
    const date = login.date;
    const region = login.region;
    const creds = login.credentials;
    creds.validate() catch return error.BadParams;
    if (login.user.len == 0 or date.len != 16 or region.len == 0) return error.BadParams;
    for (date, 0..) |ch, i| {
        const valid = switch (i) {
            8 => ch == 'T',
            15 => ch == 'Z',
            else => std.ascii.isDigit(ch),
        };
        if (!valid) return error.BadParams;
    }
    for (region) |ch| if (!std.ascii.isLower(ch) and !std.ascii.isDigit(ch) and ch != '-') return error.BadParams;
    var scope_buf: [128]u8 = undefined;
    const scope = std.fmt.bufPrint(&scope_buf, "{s}/{s}/{s}/aws4_request", .{ date[0..8], region, service }) catch return error.NoSpace;
    var w = std.Io.Writer.fixed(out);
    w.print("{s}/?", .{host}) catch return error.NoSpace;
    const start = w.end;
    const parameter = switch (target) {
        .rds => "DBUser",
        .cache => "User",
        .serverless => "ResourceType=ServerlessCache&User",
    };
    w.writeAll("Action=connect&" ++ parameter ++ "=") catch return error.NoSpace;
    sig.writeEncoded(&w, login.user, false) catch return error.NoSpace;
    w.writeByte('&') catch return error.NoSpace;
    sig.writePresignFields(&w, creds, scope, date, 900, "host") catch return error.NoSpace;

    // Hash in parts. Even a long session token is buffered only once.
    var hash = std.crypto.hash.sha2.Sha256.init(.{});
    hash.update("GET\n/\n");
    hash.update(w.buffered()[start..]);
    hash.update("\nhost:");
    hash.update(host);
    hash.update("\n\nhost\n");
    hash.update(&sig.sha256(""));
    const canonical = std.fmt.bytesToHex(hash.finalResult(), .lower);
    var buf: [256]u8 = undefined;
    const message = std.fmt.bufPrint(&buf, "AWS4-HMAC-SHA256\n{s}\n{s}\n{s}", .{ date, scope, &canonical }) catch return error.NoSpace;
    const digest = sig.signature(creds.secret, date[0..8], region, service, message) catch return error.BadParams;
    w.print("&X-Amz-Signature={s}", .{&digest}) catch return error.NoSpace;
    return w.buffered();
}

test "service-specific usernames, session tokens, and endpoint checks" {
    var buf: [1024]u8 = undefined;
    const login: Login = .{ .region = "us-east-1", .user = "db+user", .date = "20240229T130001Z", .credentials = .{ .access_key = "EXAMPLE", .secret = "test", .session_token = "a+/=" } };
    const db = try rds(&buf, "db.example.org", 5432, login);
    try std.testing.expect(std.mem.startsWith(u8, db, "db.example.org:5432/?Action=connect&DBUser=db%2Buser&"));
    try std.testing.expect(std.mem.indexOf(u8, db, "X-Amz-Security-Token=a%2B%2F%3D&") != null);
    try std.testing.expectError(error.BadParams, rds(&buf, "db.example.org/x", 5432, login));
    const cache = try elastiCache(&buf, "cache", login);
    try std.testing.expect(std.mem.startsWith(u8, cache, "cache/?Action=connect&User=db%2Buser&"));
    try std.testing.expectError(error.NoSpace, elastiCache(buf[0..4], "test", login));
}
test "serverless resource type is signed between Action and User" {
    const login: Login = .{ .credentials = .{ .access_key = "EXAMPLE", .secret = "secret" }, .user = "user", .date = "20260101T000000Z", .region = "us-east-1" };
    var out: [1024]u8 = undefined;
    const value = try elastiCacheServerless(&out, "example", login);
    try std.testing.expect(std.mem.startsWith(u8, value, "example/?Action=connect&ResourceType=ServerlessCache&User=user&"));
    try std.testing.expect(std.mem.endsWith(u8, value, "&X-Amz-Signature=c23499c1a42fa540f23ea2ac7987a5ed506d9e2105527e9c1cfc20fd32636971"));
}
