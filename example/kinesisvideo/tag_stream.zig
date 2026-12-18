const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const video = aws.kinesisvideo;
    var tags = video.Tags{};
    defer tags.deinit(a);
    try tags.map.put(a, "owner", "media");
    try video.tagStream(client, a, "zig-demo", tags);
    std.debug.print("Set owner on zig-demo\n", .{});
}
