const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.ecrpublic.describeImages(client, a, .{ .repositoryName = "zig-demo", .maxResults = 20, .nextToken = token });
        for (page.imageDetails) |image| {
            std.debug.print("{s}\n", .{image.imageDigest});
            for (image.imageTags) |tag| std.debug.print("  {s}\n", .{tag});
        }
        token = page.nextToken orelse break;
    }
}
