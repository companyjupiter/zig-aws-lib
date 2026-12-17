const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "zig-image";
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.ecr.describeImages(client, a, .{ .repositoryName = name, .nextToken = token });
        for (page.imageDetails) |image| {
            std.debug.print("{s}@{s}", .{ name, image.imageDigest });
            if (image.imageTags.len == 0) std.debug.print(" untagged", .{});
            for (image.imageTags) |tag| std.debug.print(" {s}", .{tag});
            std.debug.print("\n", .{});
        }
        token = page.nextToken orelse break;
    }
}
