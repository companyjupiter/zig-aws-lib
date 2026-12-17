const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.rekognition.listCollections(client, a, .{});
    for (result.CollectionIds) |item| std.debug.print("{s}\n", .{item});
}
