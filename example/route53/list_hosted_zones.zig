const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const dns = aws.route53;
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try dns.listHostedZones(client, a, .{ .marker = marker });
        for (page.items) |zone| {
            std.debug.print("{s} {s}\n", .{ zone.id, zone.name });
            var cursor: ?dns.Cursor = null;
            while (true) {
                const records = try dns.listResourceRecordSets(client, a, zone.id, .{ .cursor = cursor });
                for (records.items) |record| std.debug.print("  {s} {s}\n", .{ record.name, record.record_type });
                cursor = records.next orelse break;
            }
        }
        marker = page.next_marker orelse break;
    }
}
