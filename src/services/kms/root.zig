//! Symmetric KMS Encrypt and Decrypt. Pin a trusted key ARN independently of the input.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const Pages = @import("../../core/pages.zig").Pages;
const S = []const u8;

pub const Options = struct { Limit: u32 = 100, Marker: ?S = null };
pub const Keys = struct { Keys: []const struct { KeyId: S, KeyArn: S }, Truncated: bool, NextMarker: ?S = null };
pub const Metadata = struct { KeyId: S, Arn: S, KeyState: S, Enabled: bool, KeyUsage: S };
pub const Aliases = struct { Aliases: []const struct { AliasName: S, TargetKeyId: ?S = null }, Truncated: bool, NextMarker: ?S = null };

fn validateLimit(limit: u32) !void {
    if (limit == 0 or limit > 1000) return error.InvalidPageSize;
}
fn checkMarker(truncated: bool, previous: ?S, next: ?S) !void {
    if (!truncated) return;
    const marker = next orelse return error.MissingMarker;
    if (marker.len == 0 or std.mem.eql(u8, marker, previous orelse "")) return error.InvalidMarker;
}
pub fn listKeys(c: *Client, a: std.mem.Allocator, options: Options) !Keys {
    try validateLimit(options.Limit);
    const page = try c.json(a, .ListKeys, options, Keys);
    try checkMarker(page.Truncated, options.Marker, page.NextMarker);
    return page;
}
/// Iterates over the pages of listKeys. `gpa` holds only the marker. Call `deinit` when done.
pub fn listKeysPages(c: *Client, gpa: std.mem.Allocator, options: Options) Pages(listKeys, "Marker", "NextMarker") {
    return .init(c, gpa, .{options});
}
pub const Tag = struct { TagKey: S, TagValue: S };
pub const TagPage = struct { Tags: []const Tag = &.{}, Truncated: bool, NextMarker: ?S = null };
fn validateTagKey(key: S) !void {
    if (key.len == 0 or std.ascii.startsWithIgnoreCase(key, "aws:")) return error.InvalidTagKey;
}
pub fn tagResource(c: *Client, a: std.mem.Allocator, id: S, tags: []const Tag) !void {
    try validateRotationKey(id);
    if (tags.len == 0 or tags.len > 50) return error.InvalidTagCount;
    for (tags) |tag| try validateTagKey(tag.TagKey);
    return c.json(a, .KmsTagResource, .{ .KeyId = id, .Tags = tags }, void);
}
pub fn untagResource(c: *Client, a: std.mem.Allocator, id: S, keys: []const S) !void {
    try validateRotationKey(id);
    if (keys.len == 0 or keys.len > 50) return error.InvalidTagCount;
    for (keys) |key| try validateTagKey(key);
    return c.json(a, .KmsUntagResource, .{ .KeyId = id, .TagKeys = keys }, void);
}
pub fn listResourceTags(c: *Client, a: std.mem.Allocator, id: S, options: Options) !TagPage {
    try validateRotationKey(id);
    try validateLimit(options.Limit);
    const page = try c.json(a, .KmsListResourceTags, .{ .KeyId = id, .Limit = options.Limit, .Marker = options.Marker }, TagPage);
    try checkMarker(page.Truncated, options.Marker, page.NextMarker);
    return page;
}
pub const RotationStatus = struct {
    KeyRotationEnabled: bool,
    KeyId: ?S = null,
    RotationPeriodInDays: ?u32 = null,
    NextRotationDate: ?f64 = null,
    OnDemandRotationStartDate: ?f64 = null,
};
fn validateRotationKey(id: S) !void {
    if (id.len == 0 or id.len > 2048 or std.mem.startsWith(u8, id, "alias/") or std.mem.find(u8, id, ":alias/") != null) return error.InvalidKeyId;
}
/// Resolve aliases with describeKey first. Use the resulting key ID or key ARN.
pub fn getKeyRotationStatus(c: *Client, a: std.mem.Allocator, id: S) !RotationStatus {
    try validateRotationKey(id);
    return c.json(a, .GetKeyRotationStatus, .{ .KeyId = id }, RotationStatus);
}
pub fn describeKey(c: *Client, a: std.mem.Allocator, id: S) !Metadata {
    if (id.len == 0) return error.InvalidKeyId;
    return (try c.json(a, .DescribeKey, .{ .KeyId = id }, struct { KeyMetadata: Metadata })).KeyMetadata;
}
pub fn listAliases(c: *Client, a: std.mem.Allocator, key_id: ?S, options: Options) !Aliases {
    try validateLimit(options.Limit);
    const page = try c.json(a, .KmsListAliases, .{ .KeyId = key_id, .Limit = options.Limit, .Marker = options.Marker }, Aliases);
    try checkMarker(page.Truncated, options.Marker, page.NextMarker);
    return page;
}

const Response = struct {
    KeyId: S,
    EncryptionAlgorithm: S,
    Plaintext: ?S = null,
    CiphertextForRecipient: ?S = null,

    fn decode(r: Response, a: std.mem.Allocator, key_arn: S) ![]u8 {
        if (!std.mem.eql(u8, key_arn, r.KeyId)) return error.UnexpectedKey;
        if (!std.mem.eql(u8, "SYMMETRIC_DEFAULT", r.EncryptionAlgorithm) or r.CiphertextForRecipient != null)
            return error.InvalidDecryptResponse;
        const text = r.Plaintext orelse return error.InvalidDecryptResponse;
        const decoder = std.base64.standard.Decoder;
        const len = try decoder.calcSizeForSlice(text);
        if (len == 0 or len > 4096) return error.InvalidDecryptResponse;
        const out = try a.alloc(u8, len);
        errdefer std.crypto.secureZero(u8, out);
        try decoder.decode(out, text);
        return out;
    }
};

fn validateKey(client: *Client, key_arn: S) !void {
    var fields = std.mem.splitScalar(u8, key_arn, ':');
    if (!std.mem.eql(u8, fields.first(), "arn") or
        !std.mem.eql(u8, fields.next() orelse "", "aws") or
        !std.mem.eql(u8, fields.next() orelse "", "kms") or
        !std.mem.eql(u8, fields.next() orelse "", client.region)) return error.InvalidKeyArn;
    const account = fields.next() orelse return error.InvalidKeyArn;
    if (account.len != 12) return error.InvalidKeyArn;
    for (account) |ch| if (!std.ascii.isDigit(ch)) return error.InvalidKeyArn;
    const key = fields.next() orelse return error.InvalidKeyArn;
    if (!std.mem.startsWith(u8, key, "key/") or key.len <= 4 or fields.next() != null) return error.InvalidKeyArn;
}

const Encrypted = struct {
    KeyId: S,
    EncryptionAlgorithm: S,
    CiphertextBlob: S,
    fn decode(r: Encrypted, a: std.mem.Allocator, expected: S) ![]u8 {
        if (!std.mem.eql(u8, expected, r.KeyId)) return error.UnexpectedKey;
        if (!std.mem.eql(u8, r.EncryptionAlgorithm, "SYMMETRIC_DEFAULT")) return error.InvalidEncryptResponse;
        const decoder = std.base64.standard.Decoder;
        const length = try decoder.calcSizeForSlice(r.CiphertextBlob);
        if (length == 0 or length > 6144) return error.InvalidEncryptResponse;
        const blob = try a.alloc(u8, length);
        errdefer a.free(blob);
        try decoder.decode(blob, r.CiphertextBlob);
        return blob;
    }
};

/// Returns raw ciphertext. Keep the non-secret context for decryption.
/// Use a short-lived private arena for request and response buffers.
pub fn encrypt(client: *Client, a: std.mem.Allocator, key_arn: S, plaintext: S, context: anytype) ![]u8 {
    if (plaintext.len == 0 or plaintext.len > 4096) return error.InvalidPlaintext;
    try validateKey(client, key_arn);
    const enc = std.base64.standard.Encoder;
    const encoded = try a.alloc(u8, enc.calcSize(plaintext.len));
    defer std.crypto.secureZero(u8, encoded);
    const response = try client.json(a, .Encrypt, .{
        .KeyId = key_arn,
        .Plaintext = enc.encode(encoded, plaintext),
        .EncryptionAlgorithm = "SYMMETRIC_DEFAULT",
        .EncryptionContext = if (@TypeOf(context) == @TypeOf(null)) @as(?struct {}, null) else context,
    }, Encrypted);
    return response.decode(a, key_arn);
}

/// context is a struct of string pairs, or null. Use a short-lived private arena.
/// Wipe the returned plaintext after use. Never log the response or its arena.
pub fn decrypt(client: *Client, a: std.mem.Allocator, key_arn: S, ciphertext: S, context: anytype) ![]u8 {
    if (ciphertext.len == 0 or ciphertext.len > 6144) return error.InvalidCiphertext;
    try validateKey(client, key_arn);
    const enc = std.base64.standard.Encoder;
    const response = try client.json(a, .Decrypt, .{
        .KeyId = key_arn,
        .CiphertextBlob = enc.encode(try a.alloc(u8, enc.calcSize(ciphertext.len)), ciphertext),
        .EncryptionAlgorithm = "SYMMETRIC_DEFAULT",
        .EncryptionContext = if (@TypeOf(context) == @TypeOf(null)) @as(?struct {}, null) else context,
    }, Response);
    return response.decode(a, key_arn);
}

test "symmetric decrypt refuses other keys and recipient responses" {
    const a = std.testing.allocator;
    var r: Response = .{ .KeyId = "key1", .EncryptionAlgorithm = "SYMMETRIC_DEFAULT", .Plaintext = "YQ==" };
    try std.testing.expectError(error.UnexpectedKey, r.decode(a, "key2"));
    r.CiphertextForRecipient = "Yg==";
    try std.testing.expectError(error.InvalidDecryptResponse, r.decode(a, "key1"));
    var client = try Client.init(a, std.testing.io, "us-east-1");
    defer client.deinit();
    try std.testing.expectError(error.InvalidKeyArn, decrypt(&client, a, "alias/untrusted", "x", null));
}

test "symmetric encrypt checks plaintext length before signing" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var client = try Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    const arn = "arn:aws:kms:us-east-1:123456789012:key/example";
    const bytes: [4097]u8 = @splat(1);
    try std.testing.expectError(error.InvalidPlaintext, encrypt(&client, a, arn, "", null));
    try std.testing.expectError(error.InvalidPlaintext, encrypt(&client, a, arn, &bytes, null));
    try std.testing.expectError(error.MissingCredentials, encrypt(&client, a, arn, bytes[0..4096], null));
    try std.testing.expectError(error.InvalidKeyArn, encrypt(&client, a, "alias/untrusted", "x", null));
}
test "KMS ciphertext is bound to the selected symmetric key" {
    const a = std.testing.allocator;
    var response: Encrypted = .{ .KeyId = "trusted", .EncryptionAlgorithm = "SYMMETRIC_DEFAULT", .CiphertextBlob = "AP8=" };
    try std.testing.expectError(error.UnexpectedKey, response.decode(a, "other"));
    const bytes = try response.decode(a, "trusted");
    defer a.free(bytes);
    try std.testing.expectEqualSlices(u8, &.{ 0, 255 }, bytes);
    response.EncryptionAlgorithm = "other";
    try std.testing.expectError(error.InvalidEncryptResponse, response.decode(a, "trusted"));
}

test "KMS inventory page limit accepts one to 1000" {
    try validateLimit(1);
    try validateLimit(1000);
    try std.testing.expectError(error.InvalidPageSize, validateLimit(1001));
    try std.testing.expectError(error.InvalidPageSize, validateLimit(0));
}
test "KMS truncated pages require a new marker" {
    try checkMarker(false, null, null);
    try checkMarker(true, "a", "b");
    try std.testing.expectError(error.MissingMarker, checkMarker(true, null, null));
    try std.testing.expectError(error.InvalidMarker, checkMarker(true, "a", "a"));
}

test "KMS rotation accepts key identifiers but rejects aliases" {
    try validateRotationKey("arn:aws:kms:us-east-1:123456789012:key/demo");
    try std.testing.expectError(error.InvalidKeyId, validateRotationKey(""));
    try std.testing.expectError(error.InvalidKeyId, validateRotationKey("alias/demo"));
    try std.testing.expectError(error.InvalidKeyId, validateRotationKey("arn:aws:kms:us-east-1:123456789012:alias/demo"));
}

test "KMS tag keys reject reserved prefixes regardless of case" {
    try validateTagKey("owner");
    try validateTagKey("team:aws:demo");
    try std.testing.expectError(error.InvalidTagKey, validateTagKey(""));
    try std.testing.expectError(error.InvalidTagKey, validateTagKey("AwS:owner"));
}
