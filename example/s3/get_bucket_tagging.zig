const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const bucket = try aws.s3.Bucket.init(client, a, "examplebucket");
    const tags = try bucket.getBucketTagging(a);
    std.debug.print("Bucket tags: {d}\n", .{tags.len});
    var tagged: usize = 0;
    const objects = try bucket.listObjectsV2(a, "demo/");
    for (objects) |object| {
        const object_tags = try bucket.getObjectTagging(a, object.key);
        if (object_tags.len != 0) tagged += 1;
    }
    std.debug.print("Objects with tags under demo/: {d} of {d}\n", .{ tagged, objects.len });
}
