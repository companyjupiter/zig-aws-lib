const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const k = aws.kinesis;
    var after: ?[]const u8 = null;
    while (true) {
        const page = try k.listStreams(client, a, after, 100);
        for (page.StreamNames) |name| {
            const info = try k.describeStreamSummary(client, a, name);
            std.debug.print("{s} {s}, {d} open shards, {d}h retention\n", .{ name, info.StreamStatus, info.OpenShardCount, info.RetentionPeriodHours });
        }
        if (!page.HasMoreStreams) break;
        after = page.StreamNames[page.StreamNames.len - 1];
    }
}
