const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const secrets = aws.secretsmanager;
    const info = try secrets.describeSecret(client, a, "app/database");
    for (info.Tags) |tag| {
        if (!std.mem.eql(u8, tag.Key, "owner")) continue;
        if (!std.mem.eql(u8, tag.Value, "platform")) return error.UnexpectedOwner;
        try secrets.untagResource(client, a, info.ARN, &.{"owner"});
        std.debug.print("Owner tag removal submitted\n", .{});
        return;
    }
    std.debug.print("No owner tag to remove\n", .{});
}
