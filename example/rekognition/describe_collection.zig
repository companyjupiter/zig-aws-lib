const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.rekognition.describeCollection(client, a, "zig-demo");
    std.debug.print("CollectionARN: {s}\n", .{result.CollectionARN});
}
