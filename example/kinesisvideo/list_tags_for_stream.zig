const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const video = aws.kinesisvideo;
    var cursor: ?[]const u8 = null;
    while (true) {
        const streams = try video.listStreams(client, a, .{ .NextToken = cursor });
        for (streams.StreamInfoList) |stream| {
            var token: ?[]const u8 = null;
            var owned = false;
            while (true) {
                const page = try video.listTagsForStream(client, a, stream.StreamName, token);
                if (page.Tags.map.get("owner")) |owner| {
                    if (owner.len != 0) owned = true;
                }
                token = page.NextToken orelse break;
            }
            if (!owned) std.debug.print("Missing owner: {s}, retention {d} hours\n", .{ stream.StreamName, stream.DataRetentionInHours });
        }
        cursor = streams.NextToken orelse break;
    }
}
