const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const key = "arn:aws:kms:us-east-1:123456789012:key/00000000-0000-0000-0000-000000000000";
    try roundTrip(client, a, key);
}

pub fn roundTrip(client: *aws.Client, a: std.mem.Allocator, key: []const u8) !void {
    const context = .{ .app = "demo" };
    const input = "example data";
    const ciphertext = try aws.kms.encrypt(client, a, key, input, context);
    const plaintext = try aws.kms.decrypt(client, a, key, ciphertext, context);
    defer std.crypto.secureZero(u8, plaintext);
    if (!std.mem.eql(u8, input, plaintext)) return error.RoundTripFailed;
    std.debug.print("Verified KMS round trip ({d} ciphertext bytes)\n", .{ciphertext.len});
}
