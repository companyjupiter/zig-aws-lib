const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const page = try aws.ec2.describeInstances(client, a, .{ .max_results = 10 });
    for (page.instances) |instance| std.debug.print("{s} {s}\n", .{ instance.id, instance.state });
}
