const std = @import("std");
const aws = @import("aws");
const Allocator = std.mem.Allocator;

pub fn describeInstances(client: *aws.Client, a: Allocator) !void {
    const page = try aws.ec2.describeInstances(client, a, .{ .max_results = 10 });
    for (page.instances) |instance| std.debug.print("{s} {s}\n", .{ instance.id, instance.state });
}
