const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const secrets = aws.secretsmanager;
    const info = try secrets.describeSecret(client, a, "app/database");
    for (info.Tags) |tag| if (std.mem.eql(u8, tag.Key, "owner")) return error.OwnerAlreadySet;
    try secrets.tagResource(client, a, info.ARN, &.{.{ .Key = "owner", .Value = "platform" }});
    std.debug.print("Owner tag submitted\n", .{});
}
