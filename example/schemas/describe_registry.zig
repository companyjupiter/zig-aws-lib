const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.schemas.describeRegistry(client, a, "aws.events");
    std.debug.print("{s} {s}\n", .{ info.RegistryArn, info.Description orelse "no description" });
}
