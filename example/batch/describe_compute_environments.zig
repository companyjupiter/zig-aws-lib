const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.batch.describeComputeEnvironments(client, a, .{ .nextToken = token });
        for (page.computeEnvironments) |env| std.debug.print("{s} {s}\n", .{ env.computeEnvironmentName, env.status orelse "unknown" });
        token = page.nextToken orelse break;
    }
}
