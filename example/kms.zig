const std = @import("std");
const aws = @import("aws");

pub fn decrypt(client: *aws.Client, a: std.mem.Allocator) !void {
    const key = "arn:aws:kms:us-east-1:123456789012:key/00000000-0000-0000-0000-000000000000";
    // Replace with raw ciphertext and the original encryption context.
    const plaintext = try aws.kms.decrypt(client, a, key, "example-ciphertext", .{ .app = "demo" });
    defer std.crypto.secureZero(u8, plaintext);
    // Consume plaintext here without logging it.
}
