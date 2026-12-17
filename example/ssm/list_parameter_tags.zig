const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const tags = try aws.ssm.listParameterTags(client, a, "/app/region");
    std.debug.print("Tag count: {d}\n", .{tags.len});
}
