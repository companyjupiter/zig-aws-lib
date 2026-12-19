//! Regional STS. The caller decides whether to use or cache the returned credentials.
const std = @import("std");
const api = @import("../../core/client.zig");
const Credentials = @import("../../core/sigv4.zig").Credentials;
const q = @import("../../protocol/query.zig");
const S = []const u8;
const Allocator = std.mem.Allocator;

pub const Identity = struct { account: S, arn: S, user_id: S };

pub fn getCallerIdentity(c: *api.Client, a: Allocator) !Identity {
    const result = try q.child(try q.send(c, a, .GetCallerIdentity, &.{}), "GetCallerIdentityResult");
    return .{
        .account = try q.required(a, result, "Account"),
        .arn = try q.required(a, result, "Arn"),
        .user_id = try q.required(a, result, "UserId"),
    };
}

pub const Role = struct {
    arn: S,
    session_name: S,
    duration_s: u32 = 3600,
    external_id: ?S = null,
};

pub fn assumeRole(c: *api.Client, a: Allocator, role: Role) !Credentials {
    if (role.duration_s < 900 or role.duration_s > 43200) return error.InvalidDuration;
    if (!std.mem.startsWith(u8, role.arn, "arn:aws:iam::") or
        std.mem.indexOf(u8, role.arn, ":role/") == null or role.session_name.len < 2 or role.session_name.len > 64)
        return error.InvalidRole;
    for (role.session_name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_+=,.@-", ch) == null) return error.InvalidRole;
    const root = try q.send(c, a, .AssumeRole, &.{
        .{ "RoleArn", role.arn },                                                     .{ "RoleSessionName", role.session_name },
        .{ "DurationSeconds", try std.fmt.allocPrint(a, "{d}", .{role.duration_s}) }, .{ "ExternalId", role.external_id },
    });
    return parseKeys(a, root, "AssumeRoleResult", std.Io.Timestamp.now(c.http.io, .real).toSeconds());
}
pub fn assumeRoleWithWebIdentity(c: *api.Client, a: Allocator, role: Role, token: S) !Credentials {
    if (role.external_id != null or !std.mem.startsWith(u8, role.arn, "arn:aws:iam::") or std.mem.indexOf(u8, role.arn, ":role/") == null or role.session_name.len < 2 or role.session_name.len > 64) return error.InvalidRole;
    if (role.duration_s < 900 or role.duration_s > 43200) return error.InvalidDuration;
    for (role.session_name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_+=,.@-", ch) == null) return error.InvalidRole;
    if (token.len < 4 or token.len > 20000 or std.mem.indexOfAny(u8, token, " \r\n\t") != null) return error.InvalidIdentityToken;
    const root = try q.send(c, a, .AssumeRoleWithWebIdentity, &.{ .{ "RoleArn", role.arn }, .{ "RoleSessionName", role.session_name }, .{ "DurationSeconds", try std.fmt.allocPrint(a, "{d}", .{role.duration_s}) }, .{ "WebIdentityToken", token } });
    return parseKeys(a, root, "AssumeRoleWithWebIdentityResult", std.Io.Timestamp.now(c.http.io, .real).toSeconds());
}
fn parseKeys(a: Allocator, root: *const q.Element, result: S, now: i64) !Credentials {
    const item = try q.child(try q.child(root, result), "Credentials");
    const creds: Credentials = .{
        .access_key = try q.required(a, item, "AccessKeyId"),
        .secret = try q.required(a, item, "SecretAccessKey"),
        .session_token = try q.required(a, item, "SessionToken"),
        .expiration_unix = try expiration(try q.required(a, item, "Expiration")),
    };
    try creds.validate();
    if (creds.expiration_unix <= now) return error.ExpiredCredentials;
    return creds;
}

fn number(s: S) !u16 {
    for (s) |ch| if (!std.ascii.isDigit(ch)) return error.InvalidExpiration;
    return std.fmt.parseInt(u16, s, 10);
}

// STS timestamps are UTC. Truncate fractional seconds toward an earlier expiry.
pub fn expiration(s: S) !i64 {
    if (s.len < 20 or s[4] != '-' or s[7] != '-' or s[10] != 'T' or s[13] != ':' or s[16] != ':' or s[s.len - 1] != 'Z') return error.InvalidExpiration;
    if (s.len > 20) {
        if (s[19] != '.' or s.len < 22) return error.InvalidExpiration;
        for (s[20 .. s.len - 1]) |ch| if (!std.ascii.isDigit(ch)) return error.InvalidExpiration;
    }
    const year = try number(s[0..4]);
    const month = try number(s[5..7]);
    const day = try number(s[8..10]);
    const hour = try number(s[11..13]);
    const minute = try number(s[14..16]);
    const second = try number(s[17..19]);
    const epoch = std.time.epoch;
    if (year < 1970 or month < 1 or month > 12 or day < 1 or day > epoch.getDaysInMonth(year, @fromBackingInt(@intCast(month))) or hour > 23 or minute > 59 or second > 59)
        return error.InvalidExpiration;
    var days: i64 = day - 1;
    for (1970..year) |y| days += epoch.getDaysInYear(@intCast(y));
    for (1..month) |m| days += epoch.getDaysInMonth(year, @fromBackingInt(@intCast(m)));
    return ((days * 24 + hour) * 60 + minute) * 60 + second;
}

test "STS validates expiration without interpreting corrupt tokens as permanent" {
    try std.testing.expectEqual(@as(i64, 951782400), try expiration("2000-02-29T00:00:00.999Z"));
    for ([_]S{ "2023-02-29T00:00:00Z", "2024-01-01T24:00:00Z", "2024-01-01T00:00:00", "1970-01-01T00:00:00.Z" }) |s| try std.testing.expectError(error.InvalidExpiration, expiration(s));
}
