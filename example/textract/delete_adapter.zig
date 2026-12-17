const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.textract.deleteAdapter(client, a, "0123456789abcdef0123456789abcdef");
}
