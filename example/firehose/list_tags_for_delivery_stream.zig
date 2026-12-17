const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const k = aws.firehose;
    var stream_after: ?[]const u8 = null;
    while (true) {
        const streams = try k.listDeliveryStreams(client, a, .{ .ExclusiveStartDeliveryStreamName = stream_after });
        for (streams.DeliveryStreamNames) |name| {
            var tag_after: ?[]const u8 = null;
            var owned = false;
            while (true) {
                const page = try k.listTagsForDeliveryStream(client, a, name, tag_after, 50);
                for (page.Tags) |tag| {
                    if (std.mem.eql(u8, tag.Key, "owner") and tag.Value != null and tag.Value.?.len != 0) owned = true;
                }
                if (!page.HasMoreTags) break;
                tag_after = page.Tags[page.Tags.len - 1].Key;
            }
            if (!owned) std.debug.print("Missing owner: {s}\n", .{name});
        }
        if (!streams.HasMoreDeliveryStreams) break;
        const names = streams.DeliveryStreamNames;
        if (names.len == 0 or std.mem.eql(u8, names[names.len - 1], stream_after orelse "")) return error.InvalidStreamPage;
        stream_after = names[names.len - 1];
    }
}
