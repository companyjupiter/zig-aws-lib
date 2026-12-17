const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.s3.listBuckets(client, a, .{ .region = client.region, .continuation_token = token });
        for (page.items) |item| {
            const bucket = try aws.s3.Bucket.init(client, a, item.name);
            const versioning = try bucket.getBucketVersioning(a);
            std.debug.print("{s} {s} {s}\n", .{ item.name, item.region orelse client.region, @tagName(versioning.status) });
        }
        token = page.next_token orelse break;
    }
}
