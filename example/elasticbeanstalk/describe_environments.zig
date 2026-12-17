const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.elasticbeanstalk.describeEnvironments(client, a, .{ .application = "zig-demo", .next_token = token });
        for (page.items) |env| std.debug.print("{s} {s} {s}\n", .{ env.name, env.status, env.health orelse "unknown" });
        token = page.next_token orelse break;
    }
}
