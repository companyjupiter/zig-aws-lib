const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.iot.describeThing(client, a, "zig-demo");
    std.debug.print("{s} version {d}\n", .{ info.thingArn, info.version });
}
