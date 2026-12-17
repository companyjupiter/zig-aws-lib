const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const endpoint = try aws.kinesisvideo.getDataEndpoint(client, a, "zig-demo", .GET_MEDIA);
    std.debug.print("GET_MEDIA endpoint: {s}\n", .{endpoint});
}
