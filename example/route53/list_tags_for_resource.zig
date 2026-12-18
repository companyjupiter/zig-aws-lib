const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const dns = aws.route53;
    var marker: ?[]const u8 = null;
    var missing: usize = 0;
    while (true) {
        const page = try dns.listHostedZones(client, a, .{ .marker = marker });
        for (page.items) |zone| {
            const tags = try dns.listTagsForResource(client, a, .{ .hostedzone = zone.id });
            for (tags) |tag| {
                if (std.mem.eql(u8, tag.key, "owner") and tag.value != null and tag.value.?.len != 0) break;
            } else {
                missing += 1;
                std.debug.print("Missing owner: {s} ({s})\n", .{ zone.name, zone.id });
            }
        }
        marker = page.next_marker orelse break;
    }
    std.debug.print("Zones without owners: {d}\n", .{missing});
}
