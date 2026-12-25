//! The requests and responses of the benchmark, shared by the server and the client.
const std = @import("std");

pub const small = pattern(1024);
pub const large_len = 1024 * 1024;
pub const message = pattern(256);
pub const messages = 10;
/// Attributes besides the key. With their names, the item is about 1 KiB.
pub const attributes = 8;
pub const attribute = pattern(100);

/// Printable, so that it can also be JSON text.
pub fn byte(i: usize) u8 {
    return 'a' + @as(u8, @intCast(i % 26));
}

fn pattern(comptime n: usize) [n]u8 {
    @setEvalBranchQuota(n * 4);
    var bytes: [n]u8 = undefined;
    for (&bytes, 0..) |*b, i| b.* = byte(i);
    return bytes;
}
