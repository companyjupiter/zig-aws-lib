const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const k = aws.kinesis;
    var stream_after: ?[]const u8 = null;
    while (true) {
        const streams = try k.listStreams(client, a, stream_after, 100);
        for (streams.StreamNames) |name| {
            var tag_after: ?[]const u8 = null;
            var count: usize = 0;
            while (true) {
                const page = try k.listTagsForStream(client, a, name, tag_after, 50);
                count += page.Tags.len;
                if (!page.HasMoreTags) break;
                tag_after = page.Tags[page.Tags.len - 1].Key;
            }
            std.debug.print("{s}: {d} tags\n", .{ name, count });
        }
        if (!streams.HasMoreStreams) break;
        stream_after = streams.StreamNames[streams.StreamNames.len - 1];
    }
}
