const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.elasticbeanstalk.describeApplicationVersions(client, a, .{ .application = "zig-demo", .next_token = token });
        for (page.items) |version| std.debug.print("{s} {s}\n", .{ version.label, version.status orelse "unknown" });
        token = page.next_token orelse break;
    }
}
