const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const video = aws.kinesisvideo;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try video.listStreams(client, a, .{ .NextToken = token });
        for (page.StreamInfoList) |info| {
            std.debug.print("{s} {s}, retention {d}h\n", .{ info.StreamName, info.Status, info.DataRetentionInHours });
            if (std.mem.eql(u8, info.Status, "ACTIVE")) {
                const endpoint = try video.getDataEndpoint(client, a, info.StreamName, .GET_MEDIA);
                std.debug.print("  GET_MEDIA {s}\n", .{endpoint});
            }
        }
        token = page.NextToken orelse break;
    }
}
