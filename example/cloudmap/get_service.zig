const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.cloudmap.getService(client, a, "srv-0123456789abcdef");
    std.debug.print("{s} {s} instances={?}\n", .{ info.Name, info.Arn, info.InstanceCount });
}
