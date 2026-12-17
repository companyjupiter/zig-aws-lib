const std = @import("std");
const aws = @import("aws");
const sig = aws.sigv4;

// Fixed example with long-term demo credentials. Include the security token for sessions.
pub const local = true;

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const now = std.Io.Timestamp.now(client.http.io, .real).toSeconds();
    const creds = try client.resolve(now);
    const timestamp = try sig.timestamp(now);
    const date = &timestamp;
    const region = "us-east-1";
    const path = try sig.escape(a, "/demo/hello world", true);
    const hash = sig.sha256("");
    var headers = [_]sig.Header{
        .{ .name = "host", .value = "examplebucket.s3.us-east-1.amazonaws.com" },
        .{ .name = "x-amz-content-sha256", .value = &hash },
        .{ .name = "x-amz-date", .value = date },
    };
    const auth = try sig.authorization(a, .GET, path, "", &headers, &hash, date, region, "s3", creds);
    const stamp = date[0..8];
    const prepared = try sig.signPrepared(a, "GET", path, "", &headers, &hash, date, stamp, region, "s3", creds);
    if (!std.mem.eql(u8, auth, prepared)) return error.SignatureMismatch;

    const block = try sig.canonicalHeaders(a, &headers);
    const canonical = try std.fmt.allocPrint(a, "GET\n{s}\n\n{s}\n{s}\n{s}", .{ path, block.fields, block.names, hash });
    var scope_buf: [128]u8 = undefined;
    var input_buf: [256]u8 = undefined;
    var auth_buf: [512]u8 = undefined;
    const scope = try sig.credentialScope(stamp, region, "s3", &scope_buf);
    const input = try sig.stringToSign(date, scope, canonical, &input_buf);
    var key = sig.deriveSigningKey(creds.secret, stamp, region, "s3");
    defer std.crypto.secureZero(u8, &key);
    const digest = sig.signWithKey(&key, input);
    const direct = try sig.signature(creds.secret, stamp, region, "s3", input);
    if (!std.mem.eql(u8, &direct, &digest)) return error.SignatureMismatch;
    const header = try sig.authorizationHeader(creds.access_key, scope, block.names, &digest, &auth_buf);
    if (!std.mem.eql(u8, auth, header)) return error.SignatureMismatch;

    var query = std.Io.Writer.Allocating.init(a);
    try sig.writePresignFields(&query.writer, creds, scope, date, 60, "host");
    try query.writer.writeAll("&versionId=");
    try sig.writeEncoded(&query.writer, "version+1", false);
}
