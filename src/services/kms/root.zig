//! Symmetric KMS Decrypt. Pin a trusted key ARN independently of the input.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;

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

/// context is a struct of string pairs, or null. Use a short-lived private arena.
/// Wipe the returned plaintext after use. Never log the response or its arena.
pub fn decrypt(client: *Client, a: std.mem.Allocator, key_arn: S, ciphertext: S, context: anytype) ![]u8 {
    if (ciphertext.len == 0 or ciphertext.len > 6144) return error.InvalidCiphertext;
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
