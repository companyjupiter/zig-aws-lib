const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var tags = aws.kinesis.TagMap{};
    defer tags.deinit(a);
    try tags.map.put(a, "demo-owner", "analytics");
    try aws.kinesis.addTagsToStream(client, a, "zig-demo", tags);
    std.debug.print("Set demo-owner on zig-demo\n", .{});
}
