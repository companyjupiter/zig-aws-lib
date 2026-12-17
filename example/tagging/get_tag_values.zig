const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.tagging.getTagValues(client, a, "Environment", null);
    for (result.TagValues) |item| std.debug.print("{s}\n", .{item});
}
