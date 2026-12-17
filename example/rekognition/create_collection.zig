const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.rekognition.createCollection(client, a, "zig-demo");
    std.debug.print("CollectionArn: {s}\n", .{result.CollectionArn});
}
