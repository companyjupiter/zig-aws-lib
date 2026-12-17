const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.textract.updateAdapter(client, a, .{ .AdapterId = "0123456789abcdef0123456789abcdef", .AdapterName = "zig-updated" });
}
