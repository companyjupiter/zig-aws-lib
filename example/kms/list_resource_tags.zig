const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const kms = aws.kms;
    const key = try kms.describeKey(client, a, "alias/zig-demo");
    var options = kms.Options{};
    var owned = false;
    while (true) {
        const page = try kms.listResourceTags(client, a, key.KeyId, options);
        for (page.Tags) |tag| {
            if (std.mem.eql(u8, tag.TagKey, "demo-owner") and tag.TagValue.len > 0) owned = true;
        }
        if (!page.Truncated) break;
        options.Marker = page.NextMarker;
    }
    const status = try kms.getKeyRotationStatus(client, a, key.KeyId);
    std.debug.print("{s} demo-owner present={}, automatic rotation={}\n", .{ key.KeyId, owned, status.KeyRotationEnabled });
}
